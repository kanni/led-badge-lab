import SwiftUI

@main
struct LEDLabApp: App {
    @State private var model: LabModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        if let demo = Demo.model() {
            _model = State(initialValue: demo)
            return
        }
        #endif
        _model = State(initialValue: LabModel())
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if Demo.showsGallery {
            NavigationStack {
                ComponentGallery()
            }
            .environment(\.ledTint, model.ledTint)
            .preferredColorScheme(.dark)
        } else {
            RootView(model: model)
        }
        #else
        RootView(model: model)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
            if phase != .inactive { model.live.setInFront(phase == .active) }
        }
    }
}
