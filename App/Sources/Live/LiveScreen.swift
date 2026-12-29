import SwiftUI

/// The badge on the Live screen: what the camera's picture looks like on the LEDs, as it goes out.
struct LiveBadge: View {
    let model: LabModel

    var body: some View {
        LEDMatrix(frame: nil, shades: model.live.shades)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Badge Preview")
            .accessibilityValue(LiveBadge.spoken(model.live.source))
            .accessibilityAddTraits(.isImage)
    }

    private static func spoken(_ source: LiveSource) -> String {
        switch source {
        case .camera: return "Live picture from the camera"
        case .subtitles: return "What you say, as moving text"
        case .doom: return "A strip of the game's picture"
        }
    }
}

/// Where the camera's picture lies on the display: as wide as the glass, with the part for the badge in view.
struct LiveLayout {
    let size: CGSize
    /// Points for one pixel of the picture.
    let scale: CGFloat
    /// Where the top of the picture lies, in points. Negative when its top is out of view.
    let top: CGFloat
    /// The part for the badge, in points.
    let window: CGRect

    init(size: CGSize, width: Int, height: Int, window part: LiveImage.Window) {
        self.size = size
        let pictureWidth: CGFloat = CGFloat(max(width, 1)), pictureHeight: CGFloat = CGFloat(max(height, 1))
        let scale: CGFloat = size.width / pictureWidth
        self.scale = scale
        let shown: CGFloat = pictureHeight * scale
        var top: CGFloat = (size.height - shown) / 2
        if shown > size.height {
            // The picture is higher than the glass: it follows the part, and stops at its own ends.
            let middle: CGFloat = CGFloat(part.y + part.height / 2) * scale
            top = min(max(size.height / 2 - middle, size.height - shown), 0)
        }
        self.top = top
        window = CGRect(x: CGFloat(part.x) * scale, y: top + CGFloat(part.y) * scale,
                        width: CGFloat(part.width) * scale, height: CGFloat(part.height) * scale)
    }
}

/// The display of the Live screen: the picture of the camera or of the game, or what was said.
struct LiveDisplay: View {
    let model: LabModel
    var readout: Readout?

    var body: some View {
        switch model.live.source {
        case .camera, .doom:
            CameraDisplay(model: model, readout: readout)
        case .subtitles:
            SubtitleDisplay(model: model, readout: readout)
        }
    }
}

/// What was said last, in plain letters, with the language that is listened for.
struct SubtitleDisplay: View {
    let model: LabModel
    var readout: Readout?
    @Environment(\.ledTint) private var tint

    var body: some View {
        let live: LiveController = model.live
        let caption: String = live.caption
        ModeGlass {
            ZStack(alignment: .bottomLeading) {
                Color.clear
                if let problem = live.problem {
                    Text(problem)
                        .font(Panel.text(12, weight: .medium))
                        .foregroundStyle(Panel.label)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if caption.isEmpty {
                    Text("Say something.")
                        .font(Panel.text(12, weight: .medium))
                        .foregroundStyle(Panel.dim)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // The newest words are at the bottom. Older ones leave at the top.
                    Text(caption)
                        .font(Panel.mono(15, weight: .medium))
                        .foregroundStyle(tint.color(white: 0.4))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 24)
                        .clipped()
                }
            }
            .overlay(alignment: .topLeading) {
                ReadoutPlate(readout: readout)
            }
            .overlay(alignment: .bottomLeading) {
                GlassCaption(text: live.problem == nil ? "LISTENING" : "MICROPHONE")
                    .padding(.leading, 10)
                    .padding(.bottom, 6)
            }
            .overlay(alignment: .bottomTrailing) {
                GlassCaption(text: live.language.uppercased())
                    .padding(.trailing, 10)
                    .padding(.bottom, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What Was Said")
        .accessibilityValue(live.problem ?? (caption.isEmpty ? "Nothing yet" : caption))
    }
}

/// The picture of the camera or of the game, with a frame around the part that the badge shows.
/// Drag to move the frame, pinch to make it smaller or larger.
struct CameraDisplay: View {
    let model: LabModel
    var readout: Readout?

    @Environment(\.ledTint) private var tint
    @State private var dragStart: LiveLook?
    @State private var pinchStart: Double?

    var body: some View {
        let live: LiveController = model.live
        GeometryReader { proxy in
            glass(live: live, size: proxy.size)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(live.source == .doom ? "Game Picture" : "Camera Picture")
        .accessibilityValue(live.problem ?? "The frame marks the part that the badge shows")
        .accessibilityActions {
            Button("Zoom In") { live.edit { $0.zoom = min($0.zoom * 1.25, LiveLook.zooms.high) } }
            Button("Zoom Out") { live.edit { $0.zoom = max($0.zoom / 1.25, LiveLook.zooms.low) } }
            Button("Move Up") { live.edit { $0.panY = max($0.panY - 0.25, -1) } }
            Button("Move Down") { live.edit { $0.panY = min($0.panY + 0.25, 1) } }
            Button("Move Left") { live.edit { $0.panX = max($0.panX - 0.25, -1) } }
            Button("Move Right") { live.edit { $0.panX = min($0.panX + 0.25, 1) } }
        }
    }

    private func glass(live: LiveController, size: CGSize) -> some View {
        let layout = LiveLayout(size: size, width: live.pictureWidth, height: live.pictureHeight, window: live.window)
        return ModeGlass {
            picture(live: live, layout: layout)
            lettering(live: live)
                .frame(width: size.width, height: size.height)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(moving(live: live, layout: layout))
        .simultaneousGesture(pinching(live: live))
    }

    private func picture(live: LiveController, layout: LiveLayout) -> some View {
        let image: CGImage? = live.picture
        let height: Int = live.pictureHeight
        let mirrored: Bool = live.look.mirror
        let colour: LEDTint = tint
        return Canvas { context, size in
            guard let image = image else { return }
            if mirrored {
                // As in a mirror: the whole picture is turned around, and the frame with it.
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            let all = CGRect(x: 0, y: layout.top, width: size.width, height: CGFloat(height) * layout.scale)
            context.draw(Image(decorative: image, scale: 1), in: all)
            var outside = Path(CGRect(origin: .zero, size: size))
            outside.addRect(layout.window)
            context.fill(outside, with: .color(Color.black.opacity(0.6)), style: FillStyle(eoFill: true))
            context.stroke(Path(layout.window), with: .color(colour.on), lineWidth: 1.5)
        }
        .allowsHitTesting(false)
    }

    private func lettering(live: LiveController) -> some View {
        ZStack {
            if let problem = live.problem {
                Text(problem)
                    .font(Panel.text(12, weight: .medium))
                    .foregroundStyle(Panel.label)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            } else if live.picture == nil {
                Text(CameraDisplay.waitingText(live))
                    .font(Panel.text(12, weight: .medium))
                    .foregroundStyle(live.source == .doom && live.game.phase == .needsFile ? Panel.label : Panel.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) {
            ReadoutPlate(readout: readout)
        }
        .overlay(alignment: .bottomLeading) {
            GlassCaption(text: live.isFrozen ? "FROZEN" : "DRAG TO MOVE · PINCH TO ZOOM")
                .padding(.leading, 10)
                .padding(.bottom, 6)
        }
        .overlay(alignment: .bottomTrailing) {
            GlassCaption(text: CameraDisplay.sourceCaption(live))
                .padding(.trailing, 10)
                .padding(.bottom, 6)
        }
        .allowsHitTesting(false)
    }

    /// What the glass says while there is no picture yet.
    private static func waitingText(_ live: LiveController) -> String {
        guard live.source == .doom else { return "Starting the camera." }
        if live.game.phase == .needsFile {
            return "Doom needs its game file, which is not part of LED Lab. Press FILE and choose DOOM1.WAD, DOOM.WAD, DOOM2.WAD or freedoom1.wad. You can also put the file into the LED Lab folder in the Files app."
        }
        return "Starting Doom."
    }

    private static func sourceCaption(_ live: LiveController) -> String {
        if live.source == .doom { return (live.game.started ?? live.game.chosen ?? "NO GAME FILE").uppercased() }
        return live.usesFront ? "FRONT CAMERA" : "BACK CAMERA"
    }

    // MARK: Touch

    /// The frame follows the finger, as far as the picture reaches.
    private func moving(live: LiveController, layout: LiveLayout) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start: LiveLook = dragStart ?? live.look
                if dragStart == nil { dragStart = start }
                let part: LiveImage.Window = LiveImage.window(width: live.pictureWidth, height: live.pictureHeight, look: start)
                let freeX: Double = (Double(live.pictureWidth) - part.width) / 2
                let freeY: Double = (Double(live.pictureHeight) - part.height) / 2
                let scale: Double = Double(max(layout.scale, 0.001))
                var dx: Double = Double(value.translation.width) / scale
                let dy: Double = Double(value.translation.height) / scale
                if start.mirror { dx = -dx }
                live.edit { look in
                    if freeX > 0.5 { look.panX = min(max(start.panX + dx / freeX, -1), 1) }
                    if freeY > 0.5 { look.panY = min(max(start.panY + dy / freeY, -1), 1) }
                }
            }
            .onEnded { _ in
                dragStart = nil
            }
    }

    private func pinching(live: LiveController) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start: Double = pinchStart ?? live.look.zoom
                if pinchStart == nil { pinchStart = start }
                let wanted: Double = start * Double(value.magnification)
                live.edit { $0.zoom = min(max(wanted, LiveLook.zooms.low), LiveLook.zooms.high) }
            }
            .onEnded { _ in
                pinchStart = nil
            }
    }
}

// MARK: Knobs

/// The knobs of the Live screen: how large the part is, and how its greys become light.
enum LiveKnobs {
    static func knobs(for source: LiveSource) -> [KnobID] {
        switch source {
        case .camera, .doom: return [.liveZoom, .liveBrightness, .liveContrast, .liveLevels]
        case .subtitles: return [.liveFont, .liveSpeed]
        }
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

// MARK: Keys

/// The key row of the Live screen: what the badge shows, and the keys that go with it.
struct LiveSourceKeys: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let live: LiveController = model.live
        HStack(spacing: Panel.keySpacing) {
            key("CAMERA", name: "Camera", isOn: live.source == .camera) {
                live.setSource(.camera)
            }
            key("SUBTITLES", name: "Subtitles", isOn: live.source == .subtitles) {
                live.setSource(.subtitles)
            }
            key("DOOM", name: "Doom", isOn: live.source == .doom) {
                live.setSource(.doom)
            }
            switch live.source {
            case .camera:
                key("FLIP", name: live.usesFront ? "Use the Back Camera" : "Use the Front Camera", isOn: false) {
                    live.setFront(!live.usesFront)
                }
                key("FREEZE", name: "Freeze the Picture", isOn: live.isFrozen) {
                    live.setFrozen(!live.isFrozen)
                }
            case .subtitles:
                key("CLEAR", name: "Clear the Text", isOn: false) {
                    live.clearSubtitles()
                }
            case .doom:
                GameFileKey(model: model)
            }
        }
    }

    private func key(_ title: String, name: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Panel.text(10.5))
                .foregroundStyle(isOn ? Panel.lit(tint) : Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}

/// The lamp keys of the Live screen.
struct LiveLampKeys: View {
    let model: LabModel

    var body: some View {
        if model.live.source == .camera {
            cameraKeys
        } else {
            subtitleKeys
        }
    }

    private var subtitleKeys: some View {
        let live: LiveController = model.live
        let look: SubtitleLook = live.subtitleLook
        return HStack(spacing: Panel.keySpacing) {
            LampKey(title: "CAPITALS", detail: look.capitals ? "ON" : "OFF", isOn: look.capitals) {
                live.editSubtitles { $0.capitals.toggle() }
            }
            LampKey(title: "INVERT", detail: look.invert ? "ON" : "OFF", isOn: look.invert) {
                live.editSubtitles { $0.invert.toggle() }
            }
            LampKey(title: "LANGUAGE", detail: live.language.uppercased(), isOn: live.languages.count > 1, isStepped: true) {
                live.nextLanguage()
            }
            .disabled(live.languages.count < 2)
        }
    }

    private var cameraKeys: some View {
        let live: LiveController = model.live
        let look: LiveLook = live.look
        return HStack(spacing: Panel.keySpacing) {
            LampKey(title: "AUTO", detail: look.auto ? "ON" : "OFF", isOn: look.auto) {
                live.edit { $0.auto.toggle() }
            }
            LampKey(title: "DITHER", detail: look.dither ? "ON" : "OFF", isOn: look.dither) {
                live.edit { $0.dither.toggle() }
            }
            LampKey(title: "INVERT", detail: look.invert ? "ON" : "OFF", isOn: look.invert) {
                live.edit { $0.invert.toggle() }
            }
            LampKey(title: "MIRROR", detail: look.mirror ? "ON" : "OFF", isOn: look.mirror) {
                live.edit { $0.mirror.toggle() }
            }
        }
    }
}

/// The rows of controls of the Live screen, in the places of those of a design.
struct LiveControls: View {
    let model: LabModel
    let state: PanelState
    let metrics: PanelMetrics

    var body: some View {
        VStack(spacing: metrics.spacing) {
            LiveSourceKeys(model: model)
                .frame(height: metrics.waveHeight)
            LiveKnobRow(model: model, state: state, knobSize: metrics.knobSize)
            if model.live.source == .doom {
                // The game's keys take the room of the lamp keys and of the preset keys that a design has below them.
                DoomKeys(model: model)
                    .frame(height: metrics.lampHeight + metrics.spacing + metrics.presetHeight + (metrics.knobSize < 56 ? 0 : 30))
            } else {
                LiveLampKeys(model: model)
                    .frame(height: metrics.lampHeight)
            }
        }
    }
}
