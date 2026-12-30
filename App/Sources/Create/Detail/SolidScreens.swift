import SwiftUI

/// The details of a 3D shape: its angle, how it moves, how it is drawn, and its time.
struct SolidDetailsScreen: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        Form {
            PanelSection {
                SummaryLink(title: "Angle", summary: Editing.angleSummary(d.o), route: .angle)
                SummaryLink(title: "Movement", summary: Editing.movementSummary(d.o), route: .movement)
                SummaryLink(title: "Shape and Copies", summary: Editing.lookSummary(d.o), route: .look)
                SummaryLink(title: "Time", summary: Editing.timeSummary(d), route: .time)
            }
            MakeSection(model: model)
            PanelSection {
                Button("Reset Angle") {
                    model.edit(named: "Reset Angle") { Editing.resetAngle(&$0.o) }
                }
                Button("Small Random Change") { model.vary() }
                    .disabled(model.isThinking)
            }
        }
        .panelForm()
        .panelScreen("Details")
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

struct AngleScreen: View {
    let model: LabModel

    var body: some View {
        Form {
            PanelSection {
                SolidSliders(model: model, controls: SolidSettings.angles)
            }
            PanelSection {
                Button("Reset Angle") {
                    model.edit(named: "Reset Angle") { Editing.resetAngle(&$0.o) }
                }
            }
        }
        .panelForm()
        .panelScreen("Angle")
        .editorChrome(model)
    }
}

struct MovementScreen: View {
    let model: LabModel

    var body: some View {
        let o = model.design.o
        Form {
            PanelSection {
                SolidSliders(model: model, controls: SolidSettings.movement)
            }
            PanelSection(note: "Many shapes look the same after part of a turn. With this on, a spin stops there, which is calmer and smoother.") {
                Toggle("Turn One Side per Loop", isOn: Binding(get: { o.short }, set: { v in
                    model.edit(named: "Change Turning") { $0.o.short = v }
                }))
            }
            PanelSection {
                Picker("Travel", selection: Binding(get: { o.go }, set: { v in
                    model.edit(named: "Change Travel") { $0.o.go = v }
                })) {
                    ForEach(SolidSettings.travels.indices, id: \.self) { i in
                        Text(SolidSettings.travels[i]).tag(i)
                    }
                }
            }
        }
        .panelForm()
        .panelScreen("Movement")
        .editorChrome(model)
    }
}

struct LookScreen: View {
    let model: LabModel

    var body: some View {
        let o = model.design.o
        Form {
            PanelSection {
                CopiesStepper(model: model)
                SolidSliders(model: model, controls: [SolidSettings.copies[1]])
            }
            PanelSection {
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
            PanelSection {
                SolidSliders(model: model, controls: SolidSettings.look)
                Toggle("Mirror Left and Right", isOn: Binding(get: { o.mir }, set: { v in
                    model.edit(named: "Change Mirror") { $0.o.mir = v }
                }))
            }
        }
        .panelForm()
        .panelScreen("Shape and Copies")
        .editorChrome(model)
    }
}
