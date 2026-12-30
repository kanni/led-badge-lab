import SwiftUI

/// Reads and sets the knobs of a layer. Those of 3D and text are in `ModeKnobs.swift`.
enum PanelKnobs {
    /// The knobs a design shows, from left to right.
    static func knobs(for design: Design) -> [KnobID] {
        KindModules.module(for: design.kind).knobs(design)
    }

    static func reading(_ knob: KnobID, model: LabModel, state: PanelState) -> KnobReading {
        let design: Design = model.design
        var r = KnobReading()
        switch knob {
        case .solidShape, .solidSize, .copies, .roll:
            return solidReading(knob, design: design)
        case .font, .layout, .spacing:
            return textReading(knob, design: design)
        case .liveZoom, .liveBrightness, .liveContrast, .liveLevels, .liveFont, .liveSpeed:
            return LiveKnobs.reading(knob, live: model.live)
        case .shape:
            let all: [Geometry] = Instrument.geometries
            let current: Geometry? = Instrument.geometry(of: design)
            var index = -1
            if let current = current, let found = all.firstIndex(of: current) { index = found }
            r.title = "SHAPE"
            r.text = current.map { $0.name.uppercased() } ?? "PRESET"
            r.spoken = current.map { $0.name } ?? "From the preset"
            r.value = Double(max(index, 0))
            r.low = 0
            r.high = Double(max(all.count - 1, 1))
            r.step = 1
            r.reset = 0
            r.clicks = true
            r.tickCount = all.count
            r.showsArc = false
            r.editKey = "g.shape"
            r.editName = "Change Shape"
        case .size:
            let control: Control = Editing.zoomSlider
            r.title = "SIZE"
            r.text = ValueText.percent(design.g.zoom * 100)
            r.spoken = r.text
            r.value = Editing.zoomSliderValue(design.g.zoom)
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
            r.editKey = "g.zoom"
            r.editName = "Change Size"
        case .amount:
            let shown: Double = state.wantedAmount ?? model.amount
            r.title = "AMOUNT"
            r.text = ValueText.percent(shown)
            r.spoken = r.text + " lit"
            r.value = shown
            r.low = 2
            r.high = 70
            r.step = 1
            r.reset = nil
            r.editKey = "amount"
            r.editName = "Change Amount"
        case .speed:
            if design.isStill {
                let control: Control = PatternSettings.moment
                r.title = "MOMENT"
                r.text = ValueText.plain(design.moment)
                r.spoken = r.text
                r.value = design.moment
                r.low = control.low
                r.high = control.high
                r.step = control.step
                r.reset = control.start
                r.editKey = "t.at"
                r.editName = "Change Moment"
            } else {
                let control: Control = PatternSettings.badgeSpeed
                r.title = "SPEED"
                r.text = "\(design.speed)"
                r.spoken = "\(design.speed) of 8, \(design.loopText) seconds per loop"
                r.value = Double(design.speed)
                r.low = control.low
                r.high = control.high
                r.step = control.step
                r.reset = control.start
                r.clicks = true
                r.tickCount = 8
                r.editKey = "t.speed"
                r.editName = "Change Speed"
            }
        case .angle:
            let control: Control = PatternSettings.space[1]
            r.title = "ANGLE"
            r.text = ValueText.degrees(design.g.rot)
            r.spoken = "\(Int(design.g.rot.rounded())) degrees"
            r.value = design.g.rot
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
            r.tickCount = 9
            r.showsArc = false
            r.editKey = "g.rot"
            r.editName = "Change Angle"
        }
        return r
    }

    /// Sets a knob to a value that `KnobReading.snapped` gave.
    static func set(_ knob: KnobID, to value: Double, model: LabModel, state: PanelState) {
        let now: KnobReading = reading(knob, model: model, state: state)
        let key: String = now.editKey
        let name: String = now.editName
        switch knob {
        case .solidShape, .solidSize, .copies, .roll:
            setSolid(knob, to: value, key: key, name: name, model: model)
        case .font, .layout, .spacing:
            setText(knob, to: value, key: key, name: name, model: model)
        case .liveZoom, .liveBrightness, .liveContrast, .liveLevels, .liveFont, .liveSpeed:
            LiveKnobs.set(knob, to: value, live: model.live)
        case .shape:
            let all: [Geometry] = Instrument.geometries
            let index = Int(value.rounded())
            guard index >= 0, index < all.count else { return }
            let geometry: Geometry = all[index]
            if Instrument.geometry(of: model.design) == geometry { return }
            model.edit(key, named: name) { Instrument.setGeometry(geometry, in: &$0) }
        case .size:
            model.edit(key, named: name) { $0.g.zoom = Editing.zoom(fromSlider: value) }
        case .amount:
            if state.wantedAmount != nil { state.wantedAmount = value }
            model.setAmount(value)
        case .speed:
            if model.design.isStill {
                model.edit(key, named: name) { $0.moment = value }
            } else {
                model.edit(key, named: name) { $0.speed = Int(value.rounded()) }
            }
        case .angle:
            model.edit(key, named: name) { $0.g.rot = value }
        }
    }

    /// A finger came down on a knob, or left it. One drag is one step for Undo.
    static func touch(_ knob: KnobID, active: Bool, model: LabModel, state: PanelState) {
        let key: String = reading(knob, model: model, state: state).editKey
        if knob == .amount {
            state.wantedAmount = active ? model.amount : nil
        }
        model.gesture(key, active: active)
        if active {
            state.show(knob)
        } else {
            state.release(knob)
        }
    }
}

/// The knobs of the layer being edited in their recessed box: five for a pattern and a 3D shape, four or three for a text.
struct KnobRow: View {
    let model: LabModel
    let state: PanelState
    var knobSize: CGFloat = 52

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(PanelKnobs.knobs(for: model.design)) { knob in
                Knob(reading: PanelKnobs.reading(knob, model: model, state: state), size: knobSize,
                     onTouch: { active in PanelKnobs.touch(knob, active: active, model: model, state: state) },
                     onChange: { value in PanelKnobs.set(knob, to: value, model: model, state: state) })
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
        .padding(.bottom, 5)
        .panelWell()
    }
}
