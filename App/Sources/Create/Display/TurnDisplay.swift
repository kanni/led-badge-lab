import SwiftUI

/// Where the badge lies on the glass of the turning pad: in the middle, as wide as the glass, or smaller when the glass is too low for that.
struct TurnLayout {
    static let inset: CGFloat = 8

    let size: CGSize
    /// The width and height of one LED.
    let unit: CGFloat
    /// The top left corner of the badge.
    let origin: CGPoint

    init(size: CGSize) {
        self.size = size
        let width: CGFloat = max(size.width - 2 * TurnLayout.inset, 44)
        let room: CGFloat = max(size.height - 2 * TurnLayout.inset, 11)
        let unit: CGFloat = min(width / CGFloat(Badge.width), room / CGFloat(Badge.height))
        self.unit = unit
        origin = CGPoint(x: (size.width - unit * CGFloat(Badge.width)) / 2, y: (size.height - unit * CGFloat(Badge.height)) / 2)
    }

    /// The part of the glass that the badge shows.
    var badge: CGRect {
        CGRect(x: origin.x, y: origin.y, width: unit * CGFloat(Badge.width), height: unit * CGFloat(Badge.height))
    }

    /// A point of the engine, which counts in LEDs from the middle of the first LED.
    func point(_ p: Point3) -> CGPoint {
        let x: CGFloat = origin.x + (CGFloat(p.x) + 0.5) * unit
        let y: CGFloat = origin.y + (CGFloat(p.y) + 0.5) * unit
        return CGPoint(x: x, y: y)
    }
}

/// Draws the shape as glowing lines, from the edges the engine projects (`SolidRender.project`).
struct TurnPainter {
    let settings: SolidSettings
    /// The moment of the loop, 0 to 1.
    let t: Double
    let tint: LEDTint
    let layout: TurnLayout

    /// The places of the LEDs as faint dots over the whole glass, and the edge of the badge as a dashed frame.
    static func drawGrid(in context: inout GraphicsContext, layout: TurnLayout, tint: LEDTint) {
        let unit: CGFloat = layout.unit
        guard unit > 1 else { return }
        let above: Int = max(Int((layout.origin.y / unit).rounded(.up)), 0)
        let below: Int = max(Int(((layout.size.height - layout.badge.maxY) / unit).rounded(.up)), 0)
        let beside: Int = max(Int((layout.origin.x / unit).rounded(.down)), 0)
        var inside = Path()
        var outside = Path()
        for row in (-above)..<(Badge.height + below) {
            let y: CGFloat = layout.origin.y + (CGFloat(row) + 0.5) * unit
            let isRow: Bool = row >= 0 && row < Badge.height
            for column in (-beside)..<(Badge.width + beside) {
                let isBadge: Bool = isRow && column >= 0 && column < Badge.width
                let x: CGFloat = layout.origin.x + (CGFloat(column) + 0.5) * unit
                let dot = CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)
                if isBadge {
                    inside.addRect(dot)
                } else {
                    outside.addRect(dot)
                }
            }
        }
        context.fill(outside, with: .color(tint.color(0.22, white: 0.1)))
        context.fill(inside, with: .color(tint.color(0.5, white: 0.1)))
        let frame: CGRect = layout.badge.insetBy(dx: -1, dy: -1)
        context.stroke(Path(frame), with: .color(LEDColor.frame), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
    }

    func draw(in context: inout GraphicsContext) {
        guard layout.unit > 1 else { return }
        guard settings.mir else {
            drawCopies(in: &context)
            return
        }
        // The badge shows its left half again on the right, turned over.
        let middle: CGFloat = layout.badge.midX
        let height: CGFloat = layout.size.height
        var left: GraphicsContext = context
        left.clip(to: Path(CGRect(x: 0, y: 0, width: middle, height: height)))
        drawCopies(in: &left)
        var right: GraphicsContext = context
        right.clip(to: Path(CGRect(x: middle, y: 0, width: layout.size.width - middle, height: height)))
        right.translateBy(x: 2 * middle, y: 0)
        right.scaleBy(x: -1, y: 1)
        drawCopies(in: &right)
    }

    private func drawCopies(in context: inout GraphicsContext) {
        let copies: [SolidCopy] = SolidRender.project(settings, t)
        for copy in copies {
            drawCopy(copy, in: &context)
        }
    }

    /// In the order of the turning pad of the Adjust screen: far edges, faces, near edges, curves.
    private func drawCopy(_ copy: SolidCopy, in context: inout GraphicsContext) {
        var farLines = Path()
        var nearLines = Path()
        for line in copy.lines {
            if line.far {
                add([line.a, line.b], to: &farLines)
            } else {
                add([line.a, line.b], to: &nearLines)
            }
        }
        strokeFar(farLines, in: &context)
        if settings.fill != 0 {
            for face in copy.faces {
                fill(face, in: &context)
            }
        }
        strokeNear(nearLines, in: &context)

        var farCurves = Path()
        var nearCurves = Path()
        for curve in copy.curves {
            addCurve(curve, far: &farCurves, near: &nearCurves)
        }
        strokeFar(farCurves, in: &context)
        strokeNear(nearCurves, in: &context)
    }

    private func add(_ points: [Point3], to path: inout Path) {
        guard points.count > 1 else { return }
        path.move(to: layout.point(points[0]))
        for i in 1..<points.count {
            path.addLine(to: layout.point(points[i]))
        }
    }

    /// A curve changes between near and far along its way; each stretch goes to its own path.
    private func addCurve(_ curve: SolidCopy.Curve, far: inout Path, near: inout Path) {
        let count: Int = curve.points.count
        guard count > 1 else { return }
        func isFar(_ i: Int) -> Bool {
            i < curve.far.count ? curve.far[i] : false
        }
        var start = 0
        for i in 1..<count {
            guard i == count - 1 || isFar(i + 1) != isFar(i) else { continue }
            let stretch: [Point3] = Array(curve.points[start...i])
            if isFar(i) {
                add(stretch, to: &far)
            } else {
                add(stretch, to: &near)
            }
            start = i
        }
    }

    private func fill(_ face: SolidCopy.Face, in context: inout GraphicsContext) {
        guard face.points.count > 2 else { return }
        var path = Path()
        path.move(to: layout.point(face.points[0]))
        for i in 1..<face.points.count {
            path.addLine(to: layout.point(face.points[i]))
        }
        path.closeSubpath()
        let strength: Double = 0.15 + 0.75 * face.light
        context.fill(path, with: .color(tint.color(white: 0.15).opacity(strength)))
    }

    private func strokeFar(_ path: Path, in context: inout GraphicsContext) {
        guard !path.isEmpty else { return }
        context.stroke(path, with: .color(tint.farLine),
                       style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
    }

    /// A wide soft line under a narrow bright one, which reads as a glow.
    private func strokeNear(_ path: Path, in context: inout GraphicsContext) {
        guard !path.isEmpty else { return }
        context.stroke(path, with: .color(tint.on.opacity(0.1)),
                       style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
        context.stroke(path, with: .color(tint.on.opacity(0.22)),
                       style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        context.stroke(path, with: .color(tint.line),
                       style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
    }
}

/// The display for a 3D shape: the shape as a glowing line drawing on black glass, which the finger turns.
/// The badge above shows the same moment as LEDs; here the lines are clean, and the dashed frame is the edge of the badge.
/// Custom, because no system control turns an object in space. It has the same VoiceOver actions as the preview.
struct TurnDisplay: View {
    let model: LabModel
    var readout: Readout?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.ledTint) private var tint
    @State private var isDragging = false
    /// True while a finger is down. Falls back by itself when the system takes the touch away.
    @GestureState private var isPressed = false

    init(model: LabModel, readout: Readout?) {
        self.model = model
        self.readout = readout
    }

    var body: some View {
        // Read here, so that the display is redrawn when the shape changes while the loop stands still.
        let settings: SolidSettings = model.design.o
        let paused: Bool = !model.isAnimating || scenePhase != .active
        GeometryReader { proxy in
            glassView(layout: TurnLayout(size: proxy.size), settings: settings, paused: paused)
        }
        .onChange(of: isPressed) { _, pressed in
            if !pressed { endTurn() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Turn the Shape")
        .accessibilityValue("Tilt \(Editing.number(settings.rx)) degrees, turn \(Editing.number(settings.ry)) degrees")
        .accessibilityActions {
            Button("Turn Left") { model.nudge(tilt: 0, turn: 15) }
            Button("Turn Right") { model.nudge(tilt: 0, turn: -15) }
            Button("Tilt Up") { model.nudge(tilt: -15, turn: 0) }
            Button("Tilt Down") { model.nudge(tilt: 15, turn: 0) }
        }
    }

    // MARK: The parts

    private func glassView(layout: TurnLayout, settings: SolidSettings, paused: Bool) -> some View {
        ModeGlass {
            grid(layout: layout)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                picture(layout: layout, settings: settings, date: timeline.date)
            }
            lettering(settings: settings, hasRoom: layout.size.height >= 110)
                .frame(width: layout.size.width, height: layout.size.height)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(turning)
    }

    /// Drawn once for a size and a colour, not with every frame.
    private func grid(layout: TurnLayout) -> some View {
        let colour: LEDTint = tint
        return Canvas { context, _ in
            TurnPainter.drawGrid(in: &context, layout: layout, tint: colour)
        }
        .allowsHitTesting(false)
    }

    /// The shape at one moment of the loop.
    private func picture(layout: TurnLayout, settings: SolidSettings, date: Date) -> some View {
        let painter = TurnPainter(settings: settings, t: model.moment(at: date), tint: tint, layout: layout)
        return Canvas { context, _ in
            painter.draw(in: &context)
        }
        .allowsHitTesting(false)
    }

    /// A low glass belongs to the shape alone; `hasRoom` is false there and the captions stay away.
    private func lettering(settings: SolidSettings, hasRoom: Bool) -> some View {
        let angles: String = "TILT \(Editing.number(settings.rx))°  TURN \(Editing.number(settings.ry))°"
        return ZStack {
            Color.clear
        }
        .overlay(alignment: .topLeading) {
            ReadoutPlate(readout: readout)
        }
        .overlay(alignment: .bottomLeading) {
            if hasRoom {
                GlassCaption(text: "DRAG TO TURN")
                    .padding(.leading, 10)
                    .padding(.bottom, 6)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if hasRoom {
                GlassCaption(text: angles)
                    .padding(.trailing, 10)
                    .padding(.bottom, 6)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: Touch

    /// As on the preview and on the turning pad of the Adjust screen: one drag is one step for Undo.
    private var turning: some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($isPressed) { _, pressed, _ in
                pressed = true
            }
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    model.beginTurn()
                }
                model.turn(dx: value.translation.width, dy: value.translation.height)
            }
            .onEnded { _ in
                endTurn()
            }
    }

    private func endTurn() {
        guard isDragging else { return }
        isDragging = false
        model.endTurn()
    }
}
