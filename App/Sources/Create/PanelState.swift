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
/// Which of them a layer shows is in the `KindModule` of its kind.
enum KnobID: String, CaseIterable, Identifiable {
    case shape, size, amount, speed, angle
    case solidShape, solidSize, copies, roll
    case font, layout, spacing
    /// The Live tab has its own. They are read and set in `LiveKnobs`.
    case liveZoom, liveBrightness, liveContrast, liveLevels
    case liveFont, liveSpeed

    var id: String { rawValue }
}

extension PanelState {
    /// What the display shows large while a knob turns: its name and value.
    /// On the Live tab the knobs are those of what the badge follows.
    func readout(for model: LabModel) -> Readout? {
        guard let knob = shownKnob else { return nil }
        if model.isLive {
            guard LiveKnobs.knobs(for: model.live.source).contains(knob) else { return nil }
            let reading: KnobReading = LiveKnobs.reading(knob, live: model.live)
            return Readout(title: reading.title, value: reading.text)
        }
        guard PanelKnobs.knobs(for: model.design).contains(knob) else { return nil }
        let reading: KnobReading = PanelKnobs.reading(knob, model: model, state: self)
        return Readout(title: reading.title, value: reading.text)
    }

    /// True while the keyboard is up for the text line. Then only the badge, the display and the key row stay,
    /// so that they fit above the keyboard.
    func typing(in model: LabModel) -> Bool {
        isTyping && model.design.isText
    }
}
