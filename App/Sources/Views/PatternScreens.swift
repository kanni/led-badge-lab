import SwiftUI

/// The second step for a pattern: how it moves and repeats.
struct PatternAdjustScreen: View {
    let model: LabModel

    var body: some View {
        let g = model.design.g
        Form {
            Section {
                if g.still == 0 {
                    Picker("Movement", selection: Binding(get: { g.mv }, set: { v in
                        model.edit(named: "Change Movement") { $0.g.mv = v }
                    })) {
                        Text("Backward").tag(-1)
                        Text("Forward").tag(1)
                        Text("Double").tag(2)
                        if ![-1, 1, 2].contains(g.mv) {
                            Text(g.mv == 0 ? "Frozen" : "\(g.mv) repeats").tag(g.mv)
                        }
                    }
                }
                Picker("Symmetry", selection: Binding(get: { g.sym }, set: { v in
                    model.edit(named: "Change Symmetry") { $0.g.sym = v }
                })) {
                    ForEach(PatternSettings.symmetries.indices, id: \.self) { i in
                        Text(PatternSettings.symmetries[i]).tag(i)
                    }
                }
                PatternSliders(model: model, controls: [PatternSettings.space[1]])
            }
            MakeSection(model: model)
            Section {
                Button("Small Random Change") { model.vary() }
                    .disabled(model.isThinking)
            }
        }
        .navigationTitle("Adjust")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

/// Animation or still image, and swapping light and dark. The same for patterns and 3D.
struct MakeSection: View {
    let model: LabModel

    var body: some View {
        Section {
            Toggle("Still Image", isOn: Binding(get: { model.design.isStill }, set: { v in
                model.edit(named: "Change Still Image") { $0.isStill = v }
            }))
            Toggle("Swap Light and Dark", isOn: Binding(get: { model.design.isInverted }, set: { v in
                model.edit(named: "Swap Light and Dark") { $0.isInverted = v }
            }))
        } footer: {
            if model.design.isStill {
                Text("The badge shows one picture. Choose the moment with the slider on the first screen.")
            }
        }
    }
}

/// The third step for a pattern: its layers, and how the result becomes LEDs.
struct PatternAdvancedScreen: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        Form {
            Section {
                ForEach(Array(d.ls.indices), id: \.self) { i in
                    NavigationLink(value: Route.layer(i)) {
                        LabeledContent {
                            Text(Editing.layerSummary(d, i))
                        } label: {
                            Text("\(i + 1). \(d.ls[i].function.name)")
                                .foregroundStyle(d.ls[i].on ? .primary : .secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    model.edit(named: "Remove Layer") { $0.ls.remove(atOffsets: offsets) }
                }
                .onMove { source, destination in
                    model.edit(named: "Move Layer") { $0.ls.move(fromOffsets: source, toOffset: destination) }
                }
                .deleteDisabled(d.ls.count <= 1)
                Button("Add Layer") {
                    let used = d.ls.map { $0.f }
                    let key = ["noise", "wave", "rings", "rays"].first { !used.contains($0) } ?? "custom"
                    model.edit(named: "Add Layer") { $0.ls.append(Layer(key, op: 0, amt: 0.6)) }
                    model.path.append(.layer(d.ls.count))
                }
                .disabled(d.ls.count >= 6)
            } header: {
                Text("Layers")
            } footer: {
                Text("Each layer is a function of position and time. They are combined from first to last.")
            }

            Section {
                SummaryLink(title: "LED Output", summary: Editing.outputSummary(d.g), route: .output)
                SummaryLink(title: "Signal Scope", summary: "Row \(d.g.row)", route: .scope)
                SummaryLink(title: "Space", summary: Editing.spaceSummary(d.g), route: .space)
                SummaryLink(title: "Time", summary: Editing.timeSummary(d), route: .time)
            }

            Section {
                NavigationLink("Formula Reference", value: Route.reference)
            }
        }
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .editorChrome(model)
    }
}

/// One layer: its function, its four sliders, how it joins the layers before it, and its formula.
struct LayerScreen: View {
    let model: LabModel
    let index: Int
    @State private var formula: String
    @State private var problem: String?
    @FocusState private var formulaFocused: Bool

    init(model: LabModel, index: Int) {
        self.model = model
        self.index = index
        _formula = State(initialValue: index < model.design.ls.count ? model.design.ls[index].src : "")
    }

    var body: some View {
        Group {
            if index < model.design.ls.count {
                form(model.design.ls[index])
            } else {
                ContentUnavailableView("This Layer Is Gone", systemImage: "square.3.layers.3d.slash",
                                       description: Text("It was removed. Go back to see the layers that are left."))
            }
        }
        .navigationTitle(index < model.design.ls.count ? "\(index + 1). \(model.design.ls[index].function.name)" : "Layer")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model, showsSendBar: !formulaFocused)
    }

    private func set(_ name: String, _ change: @escaping (inout Layer) -> Void) {
        model.edit(named: name) { d in
            if index < d.ls.count { change(&d.ls[index]) }
        }
    }

    /// True if this layer starts the chain, so that its way of combining has nothing to combine with.
    private func startsChain(_ layers: [Layer]) -> Bool {
        guard layers[index].op != Layer.bend else { return false }
        return !layers[..<index].contains { $0.op != Layer.bend }
    }

    @ViewBuilder
    private func form(_ layer: Layer) -> some View {
        let function = layer.function
        let layers = model.design.ls
        Form {
            Section {
                Picker("Function", selection: Binding(get: { layer.f }, set: { key in
                    set("Change Function") { layer in
                        var next = Layer(key, op: layer.op, amt: layer.amt)
                        next.on = layer.on
                        layer = next
                    }
                })) {
                    ForEach(LayerFunction.all, id: \.key) { f in
                        Text(f.name).tag(f.key)
                    }
                }
                ForEach(0..<4, id: \.self) { j in
                    let p = function.sliders[j]
                    if p.name != "Not used" && j < layer.v.count {
                        let letter = Formula.variables[7 + j]
                        ValueSlider(model, p, id: "l.\(index).v.\(j)",
                                    title: layer.f == "custom" ? "Slider \(p.name)" : "\(p.name) (\(letter))",
                                    value: layer.v[j], text: ValueText.plain(layer.v[j])) { d, v in
                            if index < d.ls.count && j < d.ls[index].v.count { d.ls[index].v[j] = v }
                        }
                    }
                }
            }

            Section {
                Picker("Combine By", selection: Binding(get: { layer.op }, set: { op in
                    set("Change Combining") { $0.op = op }
                })) {
                    ForEach(Layer.operations.indices, id: \.self) { i in
                        Text(Layer.operations[i]).tag(i)
                    }
                }
                ValueSlider(model, Control(key: "amt", name: layer.op == Layer.bend ? "Bend Strength" : "Layer Strength",
                                           low: -2, high: 2, step: 0.05, start: 1),
                            id: "l.\(index).amt", value: layer.amt, text: ValueText.plain(layer.amt)) { d, v in
                    if index < d.ls.count { d.ls[index].amt = v }
                }
                Toggle("Layer On", isOn: Binding(get: { layer.on }, set: { on in
                    set(on ? "Turn Layer On" : "Turn Layer Off") { $0.on = on }
                }))
            } footer: {
                if startsChain(layers) && layers.count > 1 && index < layers.count - 1 {
                    Text("This layer starts the chain, so only “Bend the next layers” changes anything here.")
                }
            }

            Section {
                TextField("Formula", text: $formula, axis: .vertical)
                    .font(.body.monospaced())
                    .lineLimit(2...8)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($formulaFocused)
                    .accessibilityLabel("Formula of layer \(index + 1)")
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button("Done") { formulaFocused = false }
                        }
                    }
                if formula != function.source {
                    Button("Use the Formula of \(function.name)") {
                        formula = function.source
                    }
                }
                NavigationLink("Formula Reference", value: Route.reference)
            } header: {
                Text("Formula")
            } footer: {
                if let problem = problem {
                    Label(problem + " The last working formula stays in use.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                } else {
                    Text("Values above the level light an LED. The sliders above are a, b, c and d.")
                }
            }

            Section {
                Button("Remove Layer", role: .destructive) {
                    model.edit(named: "Remove Layer") { d in
                        if index < d.ls.count && d.ls.count > 1 { d.ls.remove(at: index) }
                    }
                    if !model.path.isEmpty { model.path.removeLast() }
                }
                .disabled(layers.count <= 1)
            }
        }
        .onChange(of: layer.src) { _, source in
            // Undo, or another function, changed the formula from outside.
            if source != formula { formula = source }
        }
        .onChange(of: formula) { _, text in
            if let found = Formula.problem(in: text) {
                problem = found
            } else {
                problem = nil
                if text != layer.src {
                    model.edit("l.\(index).src", named: "Change Formula") { d in
                        if index < d.ls.count { d.ls[index].src = text }
                    }
                }
            }
        }
    }
}

struct OutputScreen: View {
    let model: LabModel

    var body: some View {
        let g = model.design.g
        Form {
            Section {
                Picker("Light an LED When", selection: Binding(get: { g.mode }, set: { v in
                    model.edit(named: "Change LED Output") { $0.g.mode = v }
                })) {
                    ForEach(PatternSettings.modes.indices, id: \.self) { i in
                        Text(PatternSettings.modes[i]).tag(i)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Light an LED When")
            }
            Section {
                PatternSliders(model: model, controls: PatternSettings.output.filter { control in
                    (control.key != "w" || g.usesBandWidth) && (control.key != "k" || g.mode == 2)
                })
            }
        }
        .navigationTitle("LED Output")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

struct SpaceScreen: View {
    let model: LabModel

    var body: some View {
        Form {
            Section {
                PatternSliders(model: model, controls: PatternSettings.space)
            }
        }
        .navigationTitle("Space")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

/// Frames, badge speed and repeats, or the moment of a still image. For patterns and 3D.
struct TimeScreen: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        // How many frames fit follows from the badge: 40 with the original firmware, far more with the lean one,
        // and a third of that when every LED has its own level of brightness.
        let isLean: Bool = model.firmware == .lean
        let limit: Int = isLean ? LeanBadge.maxFrames(shaded: d.isShaded) : Badge.maxFrames
        let frames = Control(key: "N", name: "Frames", low: 4, high: Double(limit), step: 1, start: 40)
        Form {
            Section {
                if d.isStill {
                    ValueSlider(model, PatternSettings.moment, id: "t.at", value: d.moment, text: ValueText.plain(d.moment)) { $0.moment = $1 }
                } else {
                    ValueSlider(model, frames, id: "t.N", value: Double(d.frameCount), text: "\(d.frameCount)") { $0.frameCount = Int($1) }
                    ValueSlider(model, PatternSettings.badgeSpeed, id: "t.speed", value: Double(d.speed),
                                text: "\(d.speed)", spoken: "\(d.speed) of 8, \(d.loopText) seconds per loop") { $0.speed = Int($1) }
                    if !d.isSolid {
                        ValueSlider(model, PatternSettings.repeats, id: "g.mv", value: Double(d.g.mv), text: "\(d.g.mv)") { $0.g.mv = Int($1) }
                    }
                }
            } footer: {
                if !d.isStill && isLean {
                    Text("One loop takes \(d.loopText) seconds on the badge. The preview plays at the same speed. Your badge takes up to \(limit) frames\(d.isShaded ? " with shades" : ""): more frames make the same loop slower and smoother.")
                } else if !d.isStill {
                    Text("One loop takes \(d.loopText) seconds on the badge. The preview plays at the same speed.")
                }
            }
        }
        .navigationTitle("Time")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

/// What can be written in a formula.
struct ReferenceScreen: View {
    private let variables: [(String, String)] = [
        ("x, y", "Position from the centre: x from -21.5 to 21.5, y from -5 to 5"),
        ("u, v", "The same, scaled to -1 to 1"),
        ("r, th", "Distance and angle from the centre"),
        ("t", "Time, 0 to 1 over the loop. Use tau*t with whole multiples for a clean loop"),
        ("a, b, c, d", "The four sliders of the layer"),
        ("pi, tau", "3.14159 and 6.28318")
    ]

    var body: some View {
        List {
            Section {
                Text("Write any expression. Values above the level light an LED, and most functions swing between -1 and 1.")
            }
            Section("Variables") {
                ForEach(variables, id: \.0) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.0).font(.body.monospaced())
                        Text(item.1).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section("Operators") {
                Text("+ - * / % ^ < > <= >= == != && || ! ?:")
                    .font(.body.monospaced())
            }
            Section("Functions") {
                Text(FormulaFunctions.names.joined(separator: ", "))
                    .font(.body.monospaced())
                Text("noise(x, y, z, p) repeats every p steps of z.")
                Text("cells(x, y, t) is the distance to the nearest drifting point.")
                Text("rnd(x, y, z) is a fixed random number for each whole position.")
                Text("wav(p) is the wave drawn on the main screen. It repeats every 1 of p and swings between -1 and 1.")
            }
        }
        .navigationTitle("Formula Reference")
        .navigationBarTitleDisplayMode(.inline)
        .textSelection(.enabled)
    }
}
