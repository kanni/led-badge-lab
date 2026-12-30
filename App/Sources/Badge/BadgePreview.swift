import SwiftUI

/// The live badge as the strip at the top of a screen: as wide as there is room, up to a width that leaves
/// the rest of the screen its space.
struct PreviewPanel: View {
    let model: LabModel
    /// False while the screen does not show, so that nothing plays then.
    let isActive: Bool
    var maxWidth: CGFloat = 460
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        // A phone on its side has little height to give.
        let widest: CGFloat = verticalSizeClass == .compact ? min(maxWidth, 280) : maxWidth
        LEDPreview(model: model, isActive: isActive)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: widest)
            .frame(maxWidth: .infinity)
    }
}

/// Plays the frames at the speed the badge itself would. Stops when the app is not in front.
struct LEDPreview: View {
    let model: LabModel
    let isActive: Bool
    @State private var isDragging = false

    var body: some View {
        // Read here so that this view is redrawn when new frames arrive while the preview is paused.
        let count = model.frames.count
        TimelineView(.animation(minimumInterval: model.frameInterval, paused: !model.isAnimating || !isActive || count == 0)) { timeline in
            LEDMatrix(frame: model.frame(at: timeline.date), shades: model.shades(at: timeline.date))
        }
        .contentShape(Rectangle())
        .gesture(turnGesture, including: model.design.isSolid ? .all : .subviews)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Badge Preview")
        .accessibilityValue(model.info.warning ?? model.info.text)
        .accessibilityAddTraits(.isImage)
        .accessibilityActions {
            if !model.design.isStill {
                Button(model.isPlaying ? "Pause" : "Play") { model.setPlaying(!model.isPlaying) }
            }
            if model.design.isSolid {
                Button("Turn Left") { model.nudge(tilt: 0, turn: 15) }
                Button("Turn Right") { model.nudge(tilt: 0, turn: -15) }
                Button("Tilt Up") { model.nudge(tilt: -15, turn: 0) }
                Button("Tilt Down") { model.nudge(tilt: 15, turn: 0) }
            }
        }
    }

    private var turnGesture: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    model.beginTurn()
                }
                model.turn(dx: value.translation.width, dy: value.translation.height)
            }
            .onEnded { _ in
                isDragging = false
                model.endTurn()
            }
    }
}
