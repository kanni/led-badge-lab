import SwiftUI

/// Where the picture lies on the display: as wide as the glass, with the part for the badge in view.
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

/// What the display says around a picture. It differs from source to source.
struct PictureNotes {
    /// As VoiceOver calls the picture.
    var name: String
    /// What the glass says while there is no picture yet.
    var waiting: String
    /// True when the picture waits for the user to do something. The words are lettered brighter then.
    var waitsForUser = false
    /// The small lettering at the bottom right.
    var caption: String
}

/// The picture of the camera or of a feed, with a frame around the part that the badge shows.
/// Drag to move the frame, pinch to make it smaller or larger.
struct PictureDisplay: View {
    let model: LabModel
    var readout: Readout?
    let notes: PictureNotes

    @Environment(\.ledTint) private var tint
    @State private var dragStart: LiveLook?
    @State private var pinchStart: Double?

    var body: some View {
        let live: LiveController = model.live
        GeometryReader { proxy in
            glass(live: live, size: proxy.size)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notes.name)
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
                Text(notes.waiting)
                    .font(Panel.text(12, weight: .medium))
                    .foregroundStyle(notes.waitsForUser ? Panel.label : Panel.dim)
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
            GlassCaption(text: notes.caption)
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
