import SwiftUI

/// Every screen that is pushed on the Create tab. They all work on the layer being edited.
struct DetailScreen: View {
    let model: LabModel
    let route: Route

    init(model: LabModel, route: Route) {
        self.model = model
        self.route = route
    }

    var body: some View {
        switch route {
        case .adjust: DetailsScreen(model: model)
        case .function(let index): FunctionScreen(model: model, index: index)
        case .output: OutputScreen(model: model)
        case .scope: ScopeScreen(model: model)
        case .space: SpaceScreen(model: model)
        case .time: TimeScreen(model: model)
        case .reference: ReferenceScreen()
        case .angle: AngleScreen(model: model)
        case .movement: MovementScreen(model: model)
        case .look: LookScreen(model: model)
        }
    }
}

/// The details of the layer being edited: what the knobs and keys of the panel leave out, for its kind.
struct DetailsScreen: View {
    let model: LabModel

    var body: some View {
        switch model.design.kind {
        case .pattern: PatternDetailsScreen(model: model)
        case .solid: SolidDetailsScreen(model: model)
        case .text: TextDetailsScreen(model: model)
        }
    }
}
