import SwiftUI

/// The badge on the Live screen: what the camera's picture looks like on the LEDs, as it goes out.
struct LiveBadge: View {
    let model: LabModel

    var body: some View {
        LEDMatrix(frame: nil, shades: model.live.shades)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Badge Preview")
            .accessibilityValue("Live picture from the camera")
            .accessibilityAddTraits(.isImage)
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

/// The display of the Live screen: the camera's picture, with a frame around the part that the badge shows.
/// Drag to move the frame, pinch to make it smaller or larger.
struct LiveDisplay: View {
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
        .accessibilityLabel("Camera Picture")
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
                Text("Starting the camera.")
                    .font(Panel.text(12, weight: .medium))
                    .foregroundStyle(Panel.dim)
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
            GlassCaption(text: live.usesFront ? "FRONT CAMERA" : "BACK CAMERA")
                .padding(.trailing, 10)
                .padding(.bottom, 6)
        }
        .allowsHitTesting(false)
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
    static let all: [KnobID] = [.liveZoom, .liveBrightness, .liveContrast, .liveLevels]

    static func reading(_ knob: KnobID, look: LiveLook) -> KnobReading {
        var r = KnobReading()
        switch knob {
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
        let look: LiveLook = live.look
        HStack(alignment: .top, spacing: 0) {
            ForEach(LiveKnobs.all) { knob in
                Knob(reading: LiveKnobs.reading(knob, look: look), size: knobSize,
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

/// The key row of the Live screen: which camera, and a key that holds the picture still.
struct LiveSourceKeys: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let live: LiveController = model.live
        HStack(spacing: Panel.keySpacing) {
            key("BACK CAMERA", name: "Back Camera", isOn: !live.usesFront) {
                live.setFront(false)
            }
            key("FRONT CAMERA", name: "Front Camera", isOn: live.usesFront) {
                live.setFront(true)
            }
            key("FREEZE", name: "Freeze the Picture", isOn: live.isFrozen) {
                live.setFrozen(!live.isFrozen)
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
        let live: LiveController = model.live
        let look: LiveLook = live.look
        HStack(spacing: Panel.keySpacing) {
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
            LiveLampKeys(model: model)
                .frame(height: metrics.lampHeight)
        }
    }
}
