import SwiftUI

/// The details of a 3D shape: its angle, how it moves, how it is drawn, and its time.
struct SolidDetailsScreen: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        PanelScroll {
            PanelBoard {
                BoardLink(title: "Angle", detail: Editing.angleSummary(d.o), symbol: "rotate.3d", route: .angle)
                BoardLink(title: "Movement", detail: Editing.movementSummary(d.o), symbol: "move.3d", route: .movement)
                BoardLink(title: "Shape and Copies", detail: Editing.lookSummary(d.o), symbol: "cube", route: .look)
                BoardLink(title: "Time", detail: Editing.timeSummary(d), symbol: "timer", route: .time)
            }
            MakeKeys(model: model)
        }
        .panelScreen("Details")
        .editorChrome(model)
    }
}

/// Three large knobs, one for each way to turn the shape.
struct AngleScreen: View {
    let model: LabModel

    var body: some View {
        PanelScroll {
            PanelGroup {
                SolidKnobs(model: model, controls: SolidSettings.angles, size: 92)
                    .padding(.vertical, 8)
            }
            PanelActionKey(title: "RESET ANGLE", name: "Reset Angle", symbol: "arrow.counterclockwise") {
                model.edit(named: "Reset Angle") { Editing.resetAngle(&$0.o) }
            }
            .frame(height: 48)
        }
        .panelScreen("Angle")
        .editorChrome(model)
    }
}

/// Whole turns, swaying, and the way the shape takes over the badge.
struct MovementScreen: View {
    let model: LabModel

    /// The ways to travel, in the order of `SolidSettings.travels`.
    private static let travels: [ChoiceOption<Int>] = {
        let titles: [String] = ["STAY", "SIDE TO SIDE", "CROSS", "UP + DOWN", "TOWARDS", "ORBIT"]
        let symbols: [String] = ["circle.fill", "arrow.left.and.right", "arrow.right", "arrow.up.and.down",
                                 "arrow.up.left.and.arrow.down.right", "arrow.triangle.2.circlepath"]
        var list: [ChoiceOption<Int>] = []
        for i in SolidSettings.travels.indices {
            list.append(ChoiceOption(value: i, title: titles[i], name: SolidSettings.travels[i], symbol: symbols[i]))
        }
        return list
    }()

    var body: some View {
        let o = model.design.o
        PanelScroll {
            PanelGroup("Turns per Loop") {
                VStack(spacing: 12) {
                    SolidKnobs(model: model, controls: Array(SolidSettings.movement[0..<3]), size: 72)
                    PanelSwitchRow(title: "ONE SIDE PER LOOP", name: "Turn One Side per Loop",
                                   note: "Stops a spin where the shape looks the same again.", isOn: o.short) { on in
                        model.edit(named: "Change Turning") { $0.o.short = on }
                    }
                }
            }
            PanelGroup("Sway") {
                SolidKnobs(model: model, controls: Array(SolidSettings.movement[3...]))
            }
            PanelGroup("Travel") {
                VStack(spacing: Panel.keySpacing) {
                    travelKeys(0..<3)
                    travelKeys(3..<6)
                }
            }
        }
        .panelScreen("Movement")
        .editorChrome(model)
    }

    private func travelKeys(_ range: Range<Int>) -> some View {
        ChoiceKeys(options: Array(MovementScreen.travels[range]), selected: model.design.o.go, size: 10) { way in
            model.edit(named: "Change Travel") { $0.o.go = way }
        }
        .frame(height: 46)
    }
}

/// Which shape, how many of it, its proportions, and how its surface and edges are drawn.
struct LookScreen: View {
    let model: LabModel

    private static let surfaces: [ChoiceOption<Int>] = [
        ChoiceOption(value: 0, title: "OUTLINE", name: SolidSettings.surfaces[0], symbol: "cube"),
        ChoiceOption(value: 1, title: "SOLID", name: SolidSettings.surfaces[1], symbol: "cube.fill")
    ]

    private static let farEdges: [ChoiceOption<Int>] = {
        var list: [ChoiceOption<Int>] = []
        for i in SolidSettings.farEdges.indices {
            let name: String = SolidSettings.farEdges[i]
            list.append(ChoiceOption(value: i, title: name.uppercased(), name: name + " Far Edges"))
        }
        return list
    }()

    var body: some View {
        let o = model.design.o
        PanelScroll {
            HStack(spacing: Panel.keySpacing) {
                shapeKey(o.solid)
                LampKey(title: "MIRROR", detail: o.mir ? "L-R" : "OFF", isOn: o.mir) {
                    model.edit(named: "Change Mirror") { $0.o.mir = !o.mir }
                }
                .frame(width: 84)
            }
            .frame(height: 60)
            PanelGroup("Copies") {
                HStack(spacing: 12) {
                    CountKeys(title: "COPIES", name: "Copies", value: o.num, range: 1...5) { count in
                        model.edit(named: "Change Copies") { Editing.setCopies(&$0.o, count) }
                    }
                    SolidKnobs(model: model, controls: [SolidSettings.copies[1]])
                        .frame(width: 92)
                }
            }
            PanelGroup("Body") {
                SolidKnobs(model: model, controls: SolidSettings.look, size: 72)
            }
            if o.solid.canFill {
                PanelGroup("Surface") {
                    ChoiceKeys(options: LookScreen.surfaces, selected: o.fill) { surface in
                        model.edit(named: "Change Surface") { $0.o.fill = surface }
                    }
                    .frame(height: 46)
                }
            }
            PanelGroup("Far Edges") {
                ChoiceKeys(options: LookScreen.farEdges, selected: o.back) { edges in
                    model.edit(named: "Change Far Edges") { $0.o.back = edges }
                }
                .frame(height: 46)
            }
        }
        .panelScreen("Shape and Copies")
        .editorChrome(model)
    }

    /// The shape in use. Opens the sheet with all of them.
    private func shapeKey(_ solid: Solid) -> some View {
        Button {
            model.sheet = .shapes
        } label: {
            BoardKeyLabel(title: "Shape", detail: solid.name, symbol: "square.grid.2x2.fill")
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("Shape"))
        .accessibilityValue(Text(solid.name))
        .accessibilityHint(Text("Shows all shapes"))
    }
}
