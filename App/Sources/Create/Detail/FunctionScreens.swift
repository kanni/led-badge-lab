import SwiftUI

/// What one function of a pattern looks like on its own.
private enum FunctionPicture {
    static func design(_ layer: Layer, curve: [Double]? = nil) -> Design {
        var alone: Layer = layer
        alone.op = 0
        alone.amt = 1
        alone.on = true
        var design = Design()
        design.ls = [alone]
        design.g.curve = curve
        return design
    }

    static func frame(_ layer: Layer, curve: [Double]?) -> Frame {
        Thumbnails.picture(of: design(layer, curve: curve))
    }
}

/// The functions of a pattern below each other, in the order they are combined. Each key shows its function alone.
/// EDIT brings out the small keys that move and remove them.
struct FunctionChain: View {
    let model: LabModel
    @State private var isEditing = false
    @Environment(\.ledTint) private var tint

    private static let most = 6

    var body: some View {
        let d = model.design
        PanelGroup("Functions", note: "They are combined from first to last.") {
            VStack(spacing: Panel.keySpacing) {
                ForEach(Array(d.ls.indices), id: \.self) { index in
                    row(d, index)
                }
                HStack(spacing: Panel.keySpacing) {
                    PanelActionKey(title: "ADD FUNCTION", name: "Add Function", symbol: "plus") {
                        add()
                    }
                    .disabled(d.ls.count >= FunctionChain.most)
                    ReferenceKey()
                }
                .frame(height: 44)
            }
        } accessory: {
            PanelActionKey(title: "EDIT", name: "Edit Functions", size: 10, isLit: isEditing,
                           hint: "Shows keys that move and remove functions") {
                isEditing.toggle()
            }
            .frame(width: 64, height: 34)
        }
    }

    private func row(_ d: Design, _ index: Int) -> some View {
        HStack(spacing: Panel.keySpacing) {
            functionKey(d, index)
            if isEditing {
                editKeys(index, count: d.ls.count, name: d.ls[index].function.name)
            }
        }
        .frame(height: 56)
    }

    private func functionKey(_ d: Design, _ index: Int) -> some View {
        let layer: Layer = d.ls[index]
        let name: String = layer.function.name
        let summary: String = Editing.layerSummary(d, index)
        return NavigationLink(value: Route.function(index)) {
            HStack(spacing: 10) {
                Text("\(index + 1)")
                    .font(Panel.mono(15))
                    .foregroundStyle(layer.on ? Panel.lit(tint) : Panel.dim)
                    .frame(width: 14)
                // The small keys need its room.
                if !isEditing {
                    LEDThumbnail(frame: FunctionPicture.frame(layer, curve: d.g.curve))
                        .frame(width: 96)
                        .opacity(layer.on ? 1 : 0.35)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(name.uppercased())
                        .font(Panel.text(11))
                        .foregroundStyle(layer.on ? Panel.label : Panel.dim)
                    if !summary.isEmpty {
                        Text(summary.uppercased())
                            .font(Panel.mono(9.5))
                            .foregroundStyle(layer.on ? Panel.lit(tint) : Panel.dim)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Panel.dim)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("Function \(index + 1), \(name)"))
        .accessibilityValue(Text(summary))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }

    private func editKeys(_ index: Int, count: Int, name: String) -> some View {
        HStack(spacing: Panel.keySpacing) {
            PanelActionKey(title: "", name: "Move \(name) Up", symbol: "arrowtriangle.up.fill", size: 9) {
                move(index, by: -1)
            }
            .frame(width: 36)
            .disabled(index == 0)
            PanelActionKey(title: "", name: "Move \(name) Down", symbol: "arrowtriangle.down.fill", size: 9) {
                move(index, by: 1)
            }
            .frame(width: 36)
            .disabled(index >= count - 1)
            PanelActionKey(title: "", name: "Remove \(name)", symbol: "xmark", size: 9) {
                model.edit(named: "Remove Function") { d in
                    if index < d.ls.count && d.ls.count > 1 { d.ls.remove(at: index) }
                }
            }
            .frame(width: 36)
            .disabled(count <= 1)
        }
    }

    private func move(_ index: Int, by change: Int) {
        model.edit(named: "Move Function") { d in
            let target: Int = index + change
            if d.ls.indices.contains(index) && d.ls.indices.contains(target) { d.ls.swapAt(index, target) }
        }
    }

    /// Adds one that the pattern does not have yet, and opens it.
    private func add() {
        let layers: [Layer] = model.design.ls
        let used: [String] = layers.map { $0.f }
        let key: String = ["noise", "wave", "rings", "rays"].first { !used.contains($0) } ?? "custom"
        model.edit(named: "Add Function") { $0.ls.append(Layer(key, op: 0, amt: 0.6)) }
        model.path.append(.function(layers.count))
    }
}

/// All functions a pattern can use, each with its picture. A tap sets one; the sheet stays open to try another.
private struct FunctionPicker: View {
    let current: String
    let choose: (String) -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let prefix = "function."

    private static let sections: [TileSection] = {
        var items: [TileItem] = []
        for function in LayerFunction.all {
            let design: Design = FunctionPicture.design(Layer(function.key))
            items.append(TileItem(id: FunctionPicker.prefix + function.key, name: function.name,
                                  art: { Composition(single: design) }))
        }
        return [TileSection(id: "functions", title: "", items: items)]
    }()

    var body: some View {
        let moves: Bool = !reduceMotion
        PanelSheet(title: "FUNCTIONS", name: "Functions", detents: [.medium, .large]) {
            GeometryReader { proxy in
                TimelineView(.animation(minimumInterval: 0.125, paused: !moves || scenePhase != .active)) { timeline in
                    TileGrid(sections: FunctionPicker.sections,
                             loaded: [FunctionPicker.prefix + current],
                             width: proxy.size.width,
                             time: timeline.date.timeIntervalSinceReferenceDate,
                             moves: moves,
                             onTap: { tile in choose(String(tile.id.dropFirst(FunctionPicker.prefix.count))) })
                }
            }
            .padding(.top, 8)
        }
    }
}

/// One function of a pattern: which one, its four faders, how it joins the functions before it, and its formula.
struct FunctionScreen: View {
    let model: LabModel
    let index: Int
    @State private var formula: String
    @State private var problem: String?
    @State private var showsFunctions = false
    @FocusState private var formulaFocused: Bool
    @Environment(\.ledTint) private var tint

    init(model: LabModel, index: Int) {
        self.model = model
        self.index = index
        _formula = State(initialValue: index < model.design.ls.count ? model.design.ls[index].src : "")
    }

    var body: some View {
        Group {
            if index < model.design.ls.count {
                controls(model.design.ls[index])
            } else {
                PanelScroll {
                    PanelNote(text: "This function was removed. Go back to see the functions that are left.")
                }
            }
        }
        .panelScreen(title)
        .editorChrome(model, showsSendBar: !formulaFocused)
    }

    private var title: String {
        guard index < model.design.ls.count else { return "Function" }
        return "Function \(index + 1): \(model.design.ls[index].function.name)"
    }

    private func set(_ name: String, _ change: @escaping (inout Layer) -> Void) {
        model.edit(named: name) { d in
            if index < d.ls.count { change(&d.ls[index]) }
        }
    }

    /// True if this function starts the chain, so that its way of combining has nothing to combine with.
    private func startsChain(_ layers: [Layer]) -> Bool {
        guard layers[index].op != Layer.bend else { return false }
        return !layers[..<index].contains { $0.op != Layer.bend }
    }

    private func controls(_ layer: Layer) -> some View {
        let layers: [Layer] = model.design.ls
        return PanelScroll {
            HStack(spacing: Panel.keySpacing) {
                functionKey(layer)
                LampKey(title: "FUNCTION", detail: layer.on ? "ON" : "OFF", isOn: layer.on) {
                    let on: Bool = !layer.on
                    set(on ? "Turn Function On" : "Turn Function Off") { $0.on = on }
                }
                .frame(width: 84)
            }
            .frame(height: 64)
            PanelGroup {
                VStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { slot in
                        fader(layer, slot)
                    }
                }
            }
            combining(layer, layers: layers)
            formulaGroup(layer)
            PanelActionKey(title: "REMOVE FUNCTION", name: "Remove Function", symbol: "trash") {
                remove()
            }
            .frame(height: 48)
            .disabled(layers.count <= 1)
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
        .sheet(isPresented: $showsFunctions) {
            FunctionPicker(current: layer.f) { key in
                choose(key)
            }
        }
    }

    // MARK: Which function

    private func functionKey(_ layer: Layer) -> some View {
        let name: String = layer.function.name
        return Button {
            showsFunctions = true
        } label: {
            HStack(spacing: 10) {
                LEDThumbnail(frame: FunctionPicture.frame(layer, curve: model.design.g.curve))
                    .frame(width: 112)
                Text(name.uppercased())
                    .font(Panel.text(12))
                    .foregroundStyle(Panel.lit(tint))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Panel.dim)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("Function"))
        .accessibilityValue(Text(name))
        .accessibilityHint(Text("Shows all functions"))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }

    private func choose(_ key: String) {
        guard index < model.design.ls.count, model.design.ls[index].f != key else { return }
        set("Change Function") { layer in
            var next = Layer(key, op: layer.op, amt: layer.amt)
            next.on = layer.on
            layer = next
        }
    }

    private func remove() {
        model.edit(named: "Remove Function") { d in
            if index < d.ls.count && d.ls.count > 1 { d.ls.remove(at: index) }
        }
        if !model.path.isEmpty { model.path.removeLast() }
    }

    // MARK: Its values

    /// The fader for one of the values a, b, c and d. The letter on it is how the formula calls the value.
    @ViewBuilder
    private func fader(_ layer: Layer, _ slot: Int) -> some View {
        let control: Control = layer.function.sliders[slot]
        if control.name != "Not used" && slot < layer.v.count {
            let letter: String = Formula.variables[7 + slot]
            let isCustom: Bool = layer.f == "custom"
            PanelFader(model, control, id: "l.\(index).v.\(slot)",
                       title: isCustom ? "Value" : control.name,
                       letter: letter,
                       named: isCustom ? "Slider \(letter)" : "\(control.name) (\(letter))",
                       value: layer.v[slot], text: ValueText.plain(layer.v[slot])) { d, v in
                if index < d.ls.count && slot < d.ls[index].v.count { d.ls[index].v[slot] = v }
            }
        }
    }

    // MARK: Combining

    /// The ways to combine, in the order of `Layer.operations`.
    private static let operations: [ChoiceOption<Int>] = {
        let titles: [String] = ["ADD", "MULTIPLY", "HIGHEST", "LOWEST", "DIFFERENCE", "BEND"]
        var list: [ChoiceOption<Int>] = []
        for i in Layer.operations.indices {
            let name: String = i == Layer.bend ? "Bend the next functions" : Layer.operations[i]
            list.append(ChoiceOption(value: i, title: titles[i], name: name))
        }
        return list
    }()

    private func combining(_ layer: Layer, layers: [Layer]) -> some View {
        let isBend: Bool = layer.op == Layer.bend
        let hasNoEffect: Bool = startsChain(layers) && layers.count > 1 && index < layers.count - 1
        let strength = Control(key: "amt", name: isBend ? "Bend Strength" : "Function Strength",
                               low: -2, high: 2, step: 0.05, start: 1)
        var note: String = ""
        if hasNoEffect {
            note = "This function starts the chain. Only Bend changes anything here."
        } else if isBend {
            note = "Bend shifts the functions that follow."
        }
        return PanelGroup("Combine", note: note) {
            HStack(spacing: 10) {
                DesignKnob(model: model, control: strength, id: "l.\(index).amt", title: "STRENGTH",
                           value: layer.amt, text: ValueText.plain(layer.amt), size: 72) { d, v in
                    if index < d.ls.count { d.ls[index].amt = v }
                }
                .frame(width: 88)
                VStack(spacing: Panel.keySpacing) {
                    operationKeys(0..<2, layer)
                    operationKeys(2..<4, layer)
                    operationKeys(4..<6, layer)
                }
            }
        }
    }

    private func operationKeys(_ range: Range<Int>, _ layer: Layer) -> some View {
        ChoiceKeys(options: Array(FunctionScreen.operations[range]), selected: layer.op, size: 10.5) { op in
            set("Change Combining") { $0.op = op }
        }
        .frame(height: 44)
    }

    // MARK: Formula

    private func formulaGroup(_ layer: Layer) -> some View {
        let function: LayerFunction = layer.function
        return PanelGroup("Formula", note: "Values above the level light an LED.") {
            VStack(alignment: .leading, spacing: 8) {
                PanelTextArea(prompt: "Formula", name: "Formula of function \(index + 1)", text: $formula, lines: 2...8,
                              isFocused: $formulaFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                if let problem = problem {
                    Label(problem + " The last working formula stays in use.", systemImage: "exclamationmark.triangle.fill")
                        .font(Panel.text(11, weight: .medium))
                        .foregroundStyle(Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: Panel.keySpacing) {
                    PanelActionKey(title: "RESTORE", name: "Use the Formula of \(function.name)",
                                   symbol: "arrow.counterclockwise") {
                        formula = function.source
                    }
                    .disabled(formula == function.source)
                    ReferenceKey()
                }
                .frame(height: 44)
            }
        }
    }
}
