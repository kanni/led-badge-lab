import SwiftUI

/// The knobs of the Live screen: how large the part of a picture is and how its greys become light,
/// or how spoken words are lettered. Which of them show is up to the source.
enum LiveKnobs {
    static func knobs(for source: LiveSource) -> [KnobID] {
        LiveSources.module(for: source).knobs
    }

    static func reading(_ knob: KnobID, live: LiveController) -> KnobReading {
        let look: LiveLook = live.look
        var r = KnobReading()
        switch knob {
        case .liveFont:
            let all: [PixelFont] = PixelFont.all
            let index: Int = all.firstIndex { $0.key == live.subtitleLook.font } ?? 0
            r.title = "FONT"
            r.text = all[index].name.uppercased()
            r.spoken = all[index].name
            r.value = Double(index)
            r.low = 0
            r.high = Double(max(all.count - 1, 1))
            r.step = 1
            r.reset = Double(all.firstIndex { $0.key == "headline" } ?? 0)
            r.clicks = true
            r.tickCount = all.count
            r.showsArc = false
        case .liveSpeed:
            let control: Control = SubtitleLook.speeds
            r.title = "SPEED"
            r.text = "\(live.subtitleLook.speed)"
            r.spoken = "\(live.subtitleLook.speed) of 4"
            r.value = Double(live.subtitleLook.speed)
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
            r.clicks = true
            r.tickCount = 4
        case .liveZoom:
            let control: Control = LiveLook.zooms
            r.title = "ZOOM"
            r.text = String(format: "%.1fx", look.zoom)
            r.spoken = String(format: "%.1f times", look.zoom)
            r.value = look.zoom
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
        case .liveBrightness:
            let control: Control = LiveLook.brightnesses
            let percent = Int((look.brightness * 100).rounded())
            r.title = "BRIGHT"
            r.text = percent > 0 ? "+\(percent)" : "\(percent)"
            r.spoken = "\(percent) percent"
            r.value = look.brightness
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
        case .liveContrast:
            let control: Control = LiveLook.contrasts
            let percent = Int((look.contrast * 100).rounded())
            r.title = "CONTRAST"
            r.text = "\(percent)%"
            r.spoken = "\(percent) percent"
            r.value = look.contrast
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
        default:
            let steps: [Int] = LiveLook.levelSteps
            let index: Int = steps.firstIndex(of: look.levels) ?? steps.count - 1
            r.title = "SHADES"
            r.text = "\(steps[index])"
            r.spoken = "\(steps[index]) levels of brightness"
            r.value = Double(index)
            r.low = 0
            r.high = Double(steps.count - 1)
            r.step = 1
            r.reset = Double(steps.count - 1)
            r.clicks = true
            r.tickCount = steps.count
            r.showsArc = false
        }
        return r
    }

    static func set(_ knob: KnobID, to value: Double, live: LiveController) {
        switch knob {
        case .liveFont:
            let all: [PixelFont] = PixelFont.all
            let index: Int = min(max(Int(value.rounded()), 0), all.count - 1)
            live.editSubtitles { $0.font = all[index].key }
        case .liveSpeed:
            live.editSubtitles { $0.speed = min(max(Int(value.rounded()), 1), 4) }
        case .liveZoom:
            live.edit { $0.zoom = value }
        case .liveBrightness:
            live.edit { $0.brightness = value }
        case .liveContrast:
            live.edit { $0.contrast = value }
        default:
            let steps: [Int] = LiveLook.levelSteps
            let index: Int = min(max(Int(value.rounded()), 0), steps.count - 1)
            live.edit { $0.levels = steps[index] }
        }
    }
}

/// The row of knobs of the source that shows.
struct LiveKnobRow: View {
    let model: LabModel
    let state: PanelState
    var knobSize: CGFloat = 52

    var body: some View {
        let live: LiveController = model.live
        HStack(alignment: .top, spacing: 0) {
            ForEach(LiveKnobs.knobs(for: live.source)) { knob in
                Knob(reading: LiveKnobs.reading(knob, live: live), size: knobSize,
                     onTouch: { active in
                         if active { state.show(knob) } else { state.release(knob) }
                     },
                     onChange: { value in LiveKnobs.set(knob, to: value, live: live) })
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
        .padding(.bottom, 5)
        .panelWell()
    }
}
