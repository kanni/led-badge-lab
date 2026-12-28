import SwiftUI

/// The colours of the badge itself. They do not follow light and dark mode, because the badge does not.
enum LEDColor {
    static let on = Color(red: 1, green: 0.23, blue: 0.19)
    static let off = Color(white: 0.17)
    static let offHighContrast = Color(white: 0.3)
    static let panel = Color.black
    static let line = Color(red: 1, green: 0.48, blue: 0.42)
    static let farLine = Color(red: 0.43, green: 0.18, blue: 0.17)
    static let frame = Color(white: 0.36)
}

/// The badge: a black panel with round red LEDs.
/// Custom, because no system control shows a dot matrix.
struct LEDMatrix: View {
    let frame: Frame?
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Canvas { context, size in
            let cell = size.width / CGFloat(Badge.width)
            var lit = Path()
            var dark = Path()
            for x in 0..<Badge.width {
                let column = frame.map { x < $0.count ? $0[x] : 0 } ?? 0
                for y in 0..<Badge.height {
                    let on = (column >> UInt16(y)) & 1 != 0
                    let r: CGFloat = cell * (on ? 0.44 : 0.3)
                    let cx: CGFloat = (CGFloat(x) + 0.5) * cell
                    let cy: CGFloat = (CGFloat(y) + 0.5) * cell
                    let rect = CGRect(x: cx - r, y: cy - r, width: r + r, height: r + r)
                    if on { lit.addEllipse(in: rect) } else { dark.addEllipse(in: rect) }
                }
            }
            context.fill(dark, with: .color(contrast == .increased ? LEDColor.offHighContrast : LEDColor.off))
            context.fill(lit, with: .color(LEDColor.on))
        }
        .aspectRatio(CGFloat(Badge.width) / CGFloat(Badge.height), contentMode: .fit)
        .padding(9)
        .background(LEDColor.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A small still picture of a design, for preset rows and grids.
struct LEDThumbnail: View {
    let frame: Frame?

    var body: some View {
        Canvas { context, size in
            guard let frame = frame else { return }
            let cell = size.width / CGFloat(Badge.width)
            var lit = Path()
            for x in 0..<min(Badge.width, frame.count) {
                for y in 0..<Badge.height where (frame[x] >> UInt16(y)) & 1 != 0 {
                    let side: CGFloat = cell * 0.84
                    let left: CGFloat = CGFloat(x) * cell + cell * 0.08
                    let top: CGFloat = CGFloat(y) * cell + cell * 0.08
                    lit.addRect(CGRect(x: left, y: top, width: side, height: side))
                }
            }
            context.fill(lit, with: .color(LEDColor.on))
        }
        .aspectRatio(CGFloat(Badge.width) / CGFloat(Badge.height), contentMode: .fit)
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .background(LEDColor.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The live preview with the line of facts below it.
struct PreviewPanel: View {
    let model: LabModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LEDPreview(model: model, isActive: scenePhase == .active)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                infoText
                Spacer(minLength: 0)
                if !model.design.isStill {
                    Button {
                        model.setPlaying(!model.isPlaying)
                    } label: {
                        Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                            .frame(minWidth: 28, minHeight: 22)
                    }
                    .accessibilityLabel(model.isPlaying ? "Pause Preview" : "Play Preview")
                }
            }
            .font(.footnote)
            .frame(minHeight: 22)
        }
    }

    @ViewBuilder
    private var infoText: some View {
        if let warning = model.info.warning {
            Label(warning, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(model.info.text + (model.design.isSolid && !model.hasTurned ? " · drag to turn" : ""))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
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
            LEDMatrix(frame: model.frame(at: timeline.date))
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
