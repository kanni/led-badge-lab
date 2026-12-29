import SwiftUI

/// The colours of the badge itself. They do not follow light and dark mode, because the badge does not.
enum LEDColor {
    static let panel = Color.black
    static let frame = Color(white: 0.36)
}

extension LEDTint {
    /// The lit colour, darker below a strength of 1, and mixed with white by `white`.
    func color(_ strength: Double = 1, white: Double = 0) -> Color {
        func channel(_ value: Double) -> Double { (value + (1 - value) * white) * strength }
        return Color(red: channel(lit.red), green: channel(lit.green), blue: channel(lit.blue))
    }

    var on: Color { color() }
    var line: Color { color(white: 0.3) }
    var farLine: Color { color(0.43) }

    /// A colour between almost black and lit, for a value from 0 to 1. Weak channels come in late, as in a flame.
    func heat(_ v: Double) -> Color {
        func channel(_ value: Double) -> Double {
            let share: Double = 0.3 + 0.7 * value
            return 0.07 + 0.93 * share * pow(v, 1 + (1 - value) * 2.5)
        }
        return Color(red: channel(lit.red), green: channel(lit.green), blue: channel(lit.blue))
    }
}

private struct LEDTintKey: EnvironmentKey {
    static let defaultValue = LEDTint.yellow
}

extension EnvironmentValues {
    /// The colour of the LEDs on the user's badge.
    var ledTint: LEDTint {
        get { self[LEDTintKey.self] }
        set { self[LEDTintKey.self] = newValue }
    }
}

/// The badge: small tilted LED chips behind a clear cover, in a slim black frame.
/// Custom, because no system control shows a dot matrix.
struct LEDMatrix: View {
    let frame: Frame?
    /// Levels of brightness for every LED. When set, they are drawn in place of `frame`.
    var shades: Shades?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.ledTint) private var tint

    /// Black margin between the LEDs and the frame.
    private static let border: CGFloat = 6
    private static let outer = RoundedRectangle(cornerRadius: 12, style: .continuous)
    private static let window = RoundedRectangle(cornerRadius: 8, style: .continuous)

    var body: some View {
        Color.clear
        .aspectRatio(CGFloat(Badge.width) / CGFloat(Badge.height), contentMode: .fit)
        .padding(Self.border)
        .overlay {
            // The canvas covers the border as well, so that the glow of the outer LEDs is not cut off.
            Canvas { context, size in
                context.translateBy(x: Self.border, y: Self.border)
                draw(in: &context, cell: (size.width - 2 * Self.border) / CGFloat(Badge.width))
            }
        }
        .background(LEDColor.panel, in: Self.window)
        .overlay { cover }
        .padding(4)
        .background(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.09)], startPoint: .top, endPoint: .bottom),
                    in: Self.outer)
        .overlay { Self.outer.strokeBorder(Color(white: 0.34), lineWidth: 0.5) }
    }

    /// The clear cover: one soft reflection, and an edge that catches the light.
    private var cover: some View {
        Self.window
            .fill(LinearGradient(stops: [.init(color: .white.opacity(0.13), location: 0),
                                         .init(color: .white.opacity(0.04), location: 0.34),
                                         .init(color: .clear, location: 0.345)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Self.window.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.18)],
                                                        startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            }
            .allowsHitTesting(false)
    }

    private func isLit(_ x: Int, _ y: Int) -> Bool {
        guard let frame = frame, x >= 0, x < min(Badge.width, frame.count), y >= 0, y < Badge.height else { return false }
        return (frame[x] >> UInt16(y)) & 1 != 0
    }

    /// Levels of brightness: every level is drawn as bright as it looks on the badge.
    private func drawShades(_ shades: Shades, in context: inout GraphicsContext, cell: CGFloat,
                            body: Path, bright: Path, core: Path) {
        var off = Path()
        var lit = [Path](repeating: Path(), count: 16)
        var cores = [Path](repeating: Path(), count: 16)
        var glow = [Path](repeating: Path(), count: 16)
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let center = CGPoint(x: (CGFloat(x) + 0.5) * cell, y: (CGFloat(y) + 0.5) * cell)
                let place = CGAffineTransform(translationX: center.x, y: center.y)
                let level = Int(min(shades[x * Badge.height + y], Shade.full))
                if level == 0 {
                    off.addPath(body, transform: place)
                } else {
                    lit[level].addPath(bright, transform: place)
                    cores[level].addPath(core, transform: place)
                    glow[level].addEllipse(in: CGRect(x: center.x - cell * 0.8, y: center.y - cell * 0.8, width: cell * 1.6, height: cell * 1.6))
                }
            }
        }
        let lift: Double = contrast == .increased ? 0.14 : 0
        context.fill(off, with: .color(tint.color(0.2 + lift, white: 0.25)))
        for level in 1...15 where !lit[level].isEmpty {
            let light: Double = Shade.screen[level]
            context.fill(glow[level], with: .color(tint.color().opacity(0.3 * light)))
            // The darkest levels stay a little above an LED that is off, as they do on the badge.
            context.fill(lit[level], with: .color(tint.color(0.24 + 0.76 * light)))
            context.fill(cores[level], with: .color(tint.color(white: 0.75).opacity(light)))
        }
    }

    private func draw(in context: inout GraphicsContext, cell: CGFloat) {
        // One chip around the origin, leaning to the right like the ones on the badge.
        let lean = CGAffineTransform(rotationAngle: .pi / 6)
        func chip(_ width: CGFloat, _ height: CGFloat) -> Path {
            let rect = CGRect(x: -width * cell / 2, y: -height * cell / 2, width: width * cell, height: height * cell)
            return Path(roundedRect: rect, cornerRadius: cell * 0.09).applying(lean)
        }
        let body = chip(0.4, 0.74)
        let bright = chip(0.52, 0.8)
        let core = chip(0.26, 0.42)
        if let shades = shades, shades.count >= Shade.count {
            drawShades(shades, in: &context, cell: cell, body: body, bright: bright, core: core)
            return
        }

        var far = Path(), near = Path(), lit = Path(), cores = Path(), halo = Path(), glow = Path()
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let center = CGPoint(x: (CGFloat(x) + 0.5) * cell, y: (CGFloat(y) + 0.5) * cell)
                let place = CGAffineTransform(translationX: center.x, y: center.y)
                if isLit(x, y) {
                    lit.addPath(bright, transform: place)
                    cores.addPath(core, transform: place)
                    halo.addEllipse(in: CGRect(x: center.x - cell * 0.62, y: center.y - cell * 0.62, width: cell * 1.24, height: cell * 1.24))
                    glow.addEllipse(in: CGRect(x: center.x - cell, y: center.y - cell, width: cell * 2, height: cell * 2))
                } else if isLit(x - 1, y) || isLit(x + 1, y) || isLit(x, y - 1) || isLit(x, y + 1) {
                    near.addPath(body, transform: place)
                } else {
                    far.addPath(body, transform: place)
                }
            }
        }
        let lift: Double = contrast == .increased ? 0.14 : 0
        context.fill(glow, with: .color(tint.color().opacity(0.14)))
        context.fill(halo, with: .color(tint.color().opacity(0.3)))
        context.fill(far, with: .color(tint.color(0.2 + lift, white: 0.25)))
        context.fill(near, with: .color(tint.color(0.34 + lift, white: 0.08)))
        context.fill(lit, with: .color(tint.on))
        context.fill(cores, with: .color(tint.color(white: 0.75)))
    }
}

/// A small still picture of a design, for preset rows and grids.
struct LEDThumbnail: View {
    let frame: Frame?
    @Environment(\.ledTint) private var tint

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
            context.fill(lit, with: .color(tint.on))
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
