import SwiftUI

/// The second step for a 3D shape: turn it, and choose copies and a background.
struct SolidAdjustScreen: View {
    let model: LabModel

    var body: some View {
        Form {
            Section {
                TurnPad(model: model)
                    .listRowInsets(EdgeInsets())
            } footer: {
                Text("Drag to turn the shape. The dashed frame is the edge of the badge.")
            }
            Section {
                CopiesStepper(model: model)
                BackgroundPicker(model: model, title: "Background")
            }
            MakeSection(model: model)
            Section {
                Button("Reset Angle") {
                    model.edit(named: "Reset Angle") { Editing.resetAngle(&$0.o) }
                }
                Button("Small Random Change") { model.vary() }
                    .disabled(model.isThinking)
            }
        }
        .navigationTitle("Adjust")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

struct CopiesStepper: View {
    let model: LabModel

    var body: some View {
        let count = model.design.o.num
        Stepper(value: Binding(get: { count }, set: { v in
            model.edit(named: "Change Copies") { Editing.setCopies(&$0.o, v) }
        }), in: 1...5) {
            LabeledContent("Copies", value: "\(count)")
        }
    }
}

struct BackgroundPicker: View {
    let model: LabModel
    let title: String

    var body: some View {
        Picker(title, selection: Binding(get: { model.design.o.bg }, set: { v in
            model.edit(named: "Change Background") { $0.o.bg = v }
        })) {
            Text("None").tag("")
            Text("My pattern").tag("mine")
            ForEach(Presets.patterns) { preset in
                Text(preset.name).tag(preset.name)
            }
        }
        .pickerStyle(.navigationLink)
    }
}

/// The third step for a 3D shape.
struct SolidAdvancedScreen: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        Form {
            Section {
                SummaryLink(title: "Angle", summary: Editing.angleSummary(d.o), route: .angle)
                SummaryLink(title: "Movement", summary: Editing.movementSummary(d.o), route: .movement)
                SummaryLink(title: "Shape and Copies", summary: Editing.lookSummary(d.o), route: .look)
                SummaryLink(title: "Background", summary: Editing.backgroundName(d.o.bg), route: .background)
                SummaryLink(title: "Time", summary: Editing.timeSummary(d), route: .time)
            }
        }
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

struct AngleScreen: View {
    let model: LabModel

    var body: some View {
        Form {
            Section {
                SolidSliders(model: model, controls: SolidSettings.angles)
            }
            Section {
                Button("Reset Angle") {
                    model.edit(named: "Reset Angle") { Editing.resetAngle(&$0.o) }
                }
            }
        }
        .navigationTitle("Angle")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

struct MovementScreen: View {
    let model: LabModel

    var body: some View {
        let o = model.design.o
        Form {
            Section {
                SolidSliders(model: model, controls: SolidSettings.movement)
            }
            Section {
                Toggle("Turn One Side per Loop", isOn: Binding(get: { o.short }, set: { v in
                    model.edit(named: "Change Turning") { $0.o.short = v }
                }))
            } footer: {
                Text("Many shapes look the same after part of a turn. With this on, a spin stops there, which is calmer and smoother.")
            }
            Section {
                Picker("Travel", selection: Binding(get: { o.go }, set: { v in
                    model.edit(named: "Change Travel") { $0.o.go = v }
                })) {
                    ForEach(SolidSettings.travels.indices, id: \.self) { i in
                        Text(SolidSettings.travels[i]).tag(i)
                    }
                }
            }
        }
        .navigationTitle("Movement")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

struct LookScreen: View {
    let model: LabModel

    var body: some View {
        let o = model.design.o
        Form {
            Section {
                CopiesStepper(model: model)
                SolidSliders(model: model, controls: [SolidSettings.copies[1]])
            }
            Section {
                if o.solid.canFill {
                    Picker("Surface", selection: Binding(get: { o.fill }, set: { v in
                        model.edit(named: "Change Surface") { $0.o.fill = v }
                    })) {
                        ForEach(SolidSettings.surfaces.indices, id: \.self) { i in
                            Text(SolidSettings.surfaces[i]).tag(i)
                        }
                    }
                }
                Picker("Far Edges", selection: Binding(get: { o.back }, set: { v in
                    model.edit(named: "Change Far Edges") { $0.o.back = v }
                })) {
                    ForEach(SolidSettings.farEdges.indices, id: \.self) { i in
                        Text(SolidSettings.farEdges[i]).tag(i)
                    }
                }
            }
            Section {
                SolidSliders(model: model, controls: SolidSettings.look)
                Toggle("Mirror Left and Right", isOn: Binding(get: { o.mir }, set: { v in
                    model.edit(named: "Change Mirror") { $0.o.mir = v }
                }))
            }
        }
        .navigationTitle("Shape and Copies")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

struct BackgroundScreen: View {
    let model: LabModel

    var body: some View {
        Form {
            Section {
                BackgroundPicker(model: model, title: "Pattern")
                if !model.design.o.bg.isEmpty {
                    SolidSliders(model: model, controls: [SolidSettings.backgroundAmount])
                }
            } footer: {
                Text("“My pattern” is the design you have open under Pattern. The LEDs around the shape stay dark.")
            }
        }
        .navigationTitle("Background")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

/// The shape as clean lines, larger than the badge, to turn by dragging.
/// Custom, because no system control turns an object in space. It has the same VoiceOver actions as the preview.
struct TurnPad: View {
    let model: LabModel
    @State private var isDragging = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.ledTint) private var tint

    var body: some View {
        let o = model.design.o
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.isAnimating || scenePhase != .active)) { timeline in
            let t = model.moment(at: timeline.date)
            Canvas { context, size in
                TurnPad.draw(o, t, tint: tint, in: &context, size: size)
            }
        }
        .aspectRatio(CGFloat(Badge.width) / 17, contentMode: .fit)
        .background(LEDColor.panel)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 2)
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
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Turn the Shape")
        .accessibilityValue("Tilt \(Editing.number(o.rx)) degrees, turn \(Editing.number(o.ry)) degrees")
        .accessibilityActions {
            Button("Turn Left") { model.nudge(tilt: 0, turn: 15) }
            Button("Turn Right") { model.nudge(tilt: 0, turn: -15) }
            Button("Tilt Up") { model.nudge(tilt: -15, turn: 0) }
            Button("Tilt Down") { model.nudge(tilt: 15, turn: 0) }
        }
    }

    static func draw(_ o: SolidSettings, _ t: Double, tint: LEDTint, in context: inout GraphicsContext, size: CGSize) {
        let u = size.width / CGFloat(Badge.width)
        func point(_ p: Point3) -> CGPoint {
            let x: CGFloat = (CGFloat(p.x) + 0.5) * u
            let y: CGFloat = (CGFloat(p.y) + 3.5) * u
            return CGPoint(x: x, y: y)
        }
        func stroke(_ points: [Point3], far: Bool) {
            guard points.count > 1 else { return }
            var path = Path()
            path.move(to: point(points[0]))
            for p in points.dropFirst() { path.addLine(to: point(p)) }
            context.stroke(path, with: .color(far ? tint.farLine : tint.line),
                           style: StrokeStyle(lineWidth: far ? 1.3 : 2.3, lineCap: .round, lineJoin: .round))
        }

        let frame = CGRect(x: 0.5, y: 3 * u, width: size.width - 1, height: CGFloat(Badge.height) * u)
        context.stroke(Path(frame), with: .color(LEDColor.frame), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))

        for copy in SolidRender.project(o, t) {
            for line in copy.lines where line.far { stroke([line.a, line.b], far: true) }
            if o.fill != 0 {
                for face in copy.faces where face.points.count > 2 {
                    var path = Path()
                    path.move(to: point(face.points[0]))
                    for p in face.points.dropFirst() { path.addLine(to: point(p)) }
                    path.closeSubpath()
                    let strength: Double = 0.15 + 0.75 * face.light
                    context.fill(path, with: .color(tint.color(white: 0.15).opacity(strength)))
                }
            }
            for line in copy.lines where !line.far { stroke([line.a, line.b], far: false) }
            for curve in copy.curves {
                var start = 0
                let count = curve.points.count
                guard count > 1 else { continue }
                func isFar(_ i: Int) -> Bool { i < curve.far.count ? curve.far[i] : false }
                for i in 1..<count where i == count - 1 || isFar(i + 1) != isFar(i) {
                    stroke(Array(curve.points[start...i]), far: isFar(i))
                    start = i
                }
            }
        }
    }
}
