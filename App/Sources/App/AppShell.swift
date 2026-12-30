import SwiftUI

/// The frame of the app: a tab bar with one tab for each part in `AppFeatures`, and what belongs to all of them.
/// Each tab brings its own navigation stack, so its title bar and its back button are its own.
struct RootView: View {
    @Bindable var model: LabModel
    @ObservedObject private var sender: BadgeSender
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    init(model: LabModel) {
        _model = Bindable(wrappedValue: model)
        _sender = ObservedObject(wrappedValue: model.send.sender)
    }

    /// The model decides whether a tab may open: Live, for one, needs a badge that can do it.
    private var tab: Binding<AppTab> {
        Binding(get: { model.tab }, set: { model.show($0) })
    }

    var body: some View {
        TabView(selection: tab) {
            ForEach(AppFeatures.shown(for: model)) { feature in
                feature.screen(model)
                    .tabItem {
                        Label(feature.title, systemImage: feature.symbol)
                    }
                    .tag(feature.tab)
            }
        }
        .tint(Panel.lit(model.ledTint))
        .sheet(isPresented: $sender.isChoosing, onDismiss: { sender.pickerDismissed() }) {
            BadgePickerView(sender: sender)
        }
        .environment(\.ledTint, model.ledTint) // After the sheet, so that it gets it too.
        // The panel is dark in light and dark mode alike.
        .preferredColorScheme(.dark)
        .onAppear {
            model.use(undoManager)
            if !hasAppeared {
                hasAppeared = true
                // With Reduce Motion the preview waits for its play button.
                if reduceMotion { model.setPlaying(false) }
            }
            #if DEBUG
            Demo.applyOrientation()
            #endif
        }
        .onChange(of: undoManager) { _, manager in model.use(manager) }
        .sensoryFeedback(.success, trigger: model.send.successes)
        .sensoryFeedback(.error, trigger: model.send.failures)
        .sensoryFeedback(.success, trigger: model.noticeCount)
        .sensoryFeedback(.selection, trigger: model.tab)
    }
}
