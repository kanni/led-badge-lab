import SwiftUI
import UniformTypeIdentifiers

/// The first screen: choose a preset, then change the few things that matter most.
struct HomeScreen: View {
    @Bindable var model: LabModel
    @FocusState private var isTyping: Bool

    var body: some View {
        Form {
            Section {
                PresetStrip(model: model)
                    .listRowInsets(EdgeInsets())
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text(model.design.isText ? "Styles" : "Presets")
                    Spacer()
                    Button("See All") { model.sheet = .presets }
                        .font(.subheadline)
                        .textCase(nil)
                }
            }

            if model.design.isText {
                TextSections(model: model, isTyping: $isTyping)
            } else {
                Section {
                    if model.design.isSolid {
                        Button {
                            model.sheet = .shapes
                        } label: {
                            LabeledContent {
                                HStack(spacing: 6) {
                                    Text(model.design.o.solid.name)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .imageScale(.small)
                                }
                                .foregroundStyle(Color.secondary)
                            } label: {
                                Text("Shape")
                                    .foregroundStyle(Color.primary)
                            }
                        }
                        MotionPicker(model: model)
                    }
                    PaceSlider(model: model)
                    if model.design.isSolid {
                        SolidSliders(model: model, controls: [SolidSettings.look[0]])
                    } else {
                        ValueSlider(model, Editing.zoomSlider, id: "g.zoom", value: Editing.zoomSliderValue(model.design.g.zoom),
                                    text: ValueText.percent(model.design.g.zoom * 100)) { $0.g.zoom = Editing.zoom(fromSlider: $1) }
                        AmountSlider(model: model)
                    }
                }
            }

            Section {
                SummaryLink(title: "Adjust", summary: Editing.adjustSummary(model.design), route: .adjust)
                if !model.design.isText {
                    SummaryLink(title: "Advanced", summary: Editing.advancedSummary(model.design), route: .advanced)
                }
            }
        }
        .navigationTitle("LED Lab")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("What to Make", selection: Binding(get: { model.design.kind }, set: { model.setKind($0) })) {
                    Text("Pattern").tag(DesignKind.pattern)
                    Text("3D").tag(DesignKind.solid)
                    Text("Text").tag(DesignKind.text)
                }
                .pickerStyle(.segmented)
                .frame(minWidth: 180, idealWidth: 220, maxWidth: 240)
            }
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    model.sheet = .designs
                } label: {
                    Label("My Designs", systemImage: "square.stack")
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    model.undo()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .disabled(!model.canUndo)
                MoreMenu(model: model)
            }
        }
        .editorChrome(model, showsSendBar: !isTyping, showsHint: true)
    }
}

struct MotionPicker: View {
    let model: LabModel

    var body: some View {
        let current = Motion.key(of: model.design.o)
        Picker("Motion", selection: Binding(get: { current }, set: { model.setMotion($0) })) {
            if current.isEmpty {
                Text("Custom").tag("")
            }
            ForEach(Motion.all, id: \.key) { motion in
                Text(motion.name).tag(motion.key)
            }
        }
    }
}

/// A Badge Magic file for the share sheet.
struct BadgeMagicFile: Transferable {
    let name: String
    let json: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            Data(file.json.utf8)
        }
        .suggestedFileName { $0.name }
    }
}

/// A design as a file, to keep elsewhere or to pass on.
struct SharedDesignFile: Transferable {
    let name: String
    let design: Design

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            DesignFile.data(for: file.design)
        }
        .suggestedFileName { $0.name }
    }
}

/// Everything that is not needed all the time: keeping, sharing, copying and how to send.
struct MoreMenu: View {
    let model: LabModel

    var body: some View {
        Menu {
            Section {
                Button {
                    model.keep()
                } label: {
                    Label("Keep This Design", systemImage: "bookmark")
                }
                Button {
                    model.redo()
                } label: {
                    Label("Redo", systemImage: "arrow.uturn.forward")
                }
                .disabled(!model.canRedo)
            }
            Section("Badge Magic") {
                ShareLink(item: BadgeMagicFile(name: Export.fileName(model.exportName), json: model.sharedBadgeMagicJSON),
                          preview: SharePreview(Export.fileName(model.exportName))) {
                    Label("Share File…", systemImage: "square.and.arrow.up")
                }
                Button {
                    UIPasteboard.general.string = model.badgeMagicJSON()
                    model.say("Copied")
                } label: {
                    Label("Copy JSON", systemImage: "doc.on.doc")
                }
                Button {
                    UIPasteboard.general.string = model.editorCode()
                    model.say("Copied. Paste it in the web badge editor under Import JSON.")
                } label: {
                    Label("Copy for Web Badge Editor", systemImage: "doc.on.clipboard")
                }
            }
            Section {
                Picker(selection: Binding(get: { model.ledTint }, set: { model.setLEDTint($0) })) {
                    ForEach(LEDTint.allCases) { Text($0.name).tag($0) }
                } label: {
                    Label("LED Color in Preview", systemImage: "paintpalette")
                }
                .pickerStyle(.menu)
                Picker(selection: Binding(get: { model.careful }, set: { model.setCareful($0) })) {
                    Text("Fast").tag(false)
                    Text("Careful").tag(true)
                } label: {
                    Label("Sending", systemImage: "antenna.radiowaves.left.and.right")
                }
                .pickerStyle(.menu)
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }
}
