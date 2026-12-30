import Foundation
import Observation

/// What the controls of the panel share with the display: which knob is being turned.
@Observable
final class PanelState {
    /// The knob whose name and value the display shows large, while it turns and a moment after.
    private(set) var shownKnob: KnobID?
    /// The Amount knob shows what was asked for while a finger is on it, not what came out.
    var wantedAmount: Double?
    /// True while the text line of the display has the keyboard. The rows below the key row make room for it then.
    var isTyping = false

    @ObservationIgnored private var showCount = 0

    func show(_ knob: KnobID) {
        showCount += 1
        if shownKnob != knob { shownKnob = knob }
    }

    /// Takes the read-out away after a moment, unless a knob was touched again in between.
    func release(_ knob: KnobID) {
        showCount += 1
        let count = showCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self, self.showCount == count else { return }
            self.shownKnob = nil
        }
    }
}

/// The knobs of the panel. A pattern has the first five; 3D and text have their own, and share the speed.
enum KnobID: String, CaseIterable, Identifiable {
    case shape, size, amount, speed, angle
    case solidShape, solidSize, copies, roll
    case font, layout, spacing
    /// The Live screen has its own four. They are read and set in `LiveKnobs`.
    case liveZoom, liveBrightness, liveContrast, liveLevels
    case liveFont, liveSpeed

    var id: String { rawValue }
}

/// One knob as it stands now: what it is called, what it shows and the range it turns through.
struct KnobReading {
    var title = ""
    /// The value as the panel letters it.
    var text = ""
    /// The value as VoiceOver says it.
    var spoken = ""
    var value = 0.0
    var low = 0.0
    var high = 1.0
    var step = 1.0
    /// Where a double tap puts it. Nil when the control has no natural start.
    var reset: Double?
    /// Whether each step is felt as a tick.
    var clicks = false
    /// Marks around the knob. 0 for none.
    var tickCount = 0
    var showsArc = true
    /// The key that joins the changes of one drag into one step for Undo.
    var editKey = ""
    var editName = "Change"

    var fraction: Double {
        guard high > low else { return 0 }
        return min(max((value - low) / (high - low), 0), 1)
    }

    /// The nearest value the control can take.
    func snapped(_ raw: Double) -> Double {
        let stepped: Double = low + ((raw - low) / step).rounded() * step
        return JS.fixed(min(max(stepped, low), high), 4)
    }

    /// How far one swipe of VoiceOver moves it.
    var nudge: Double {
        let steps: Double = (high - low) / step
        if steps <= 24 { return step }
        return max(step, ((high - low) / 20 / step).rounded() * step)
    }
}

/// Reads and sets the knobs. Those of 3D and text are in `ModeKnobs.swift`.
enum PanelKnobs {
    /// The knobs a design shows, from left to right.
    static func knobs(for design: Design) -> [KnobID] {
        switch design.kind {
        case .pattern:
            return [.shape, .size, .amount, .speed, .angle]
        case .solid:
            return [.solidShape, .solidSize, .copies, .speed, .roll]
        case .text:
            // Still text has no speed, so the knob goes.
            return design.isStill ? [.font, .layout, .spacing] : [.font, .layout, .spacing, .speed]
        }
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
