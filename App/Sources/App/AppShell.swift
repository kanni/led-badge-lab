import Combine
import SwiftUI
import UIKit

/// The frame of the app: the screens of the parts in `AppFeatures`, one of them showing, above the tab bar
/// with the send key in its middle. Each tab brings its own navigation stack.
struct RootView: View {
    @Bindable var model: LabModel
    @ObservedObject private var sender: BadgeSender
    @Environment(\.undoManager) private var undoManager
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false
    /// The tabs that have been open. Their screens stay, with what was opened and scrolled to.
    @State private var opened: Set<AppTab> = []
    @State private var showsKeyboard = false

    init(model: LabModel) {
        _model = Bindable(wrappedValue: model)
        _sender = ObservedObject(wrappedValue: model.send.sender)
    }

    var body: some View {
        layout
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
            .onChange(of: model.tab, initial: true) { _, tab in
                _ = opened.insert(tab)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                showsKeyboard = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                showsKeyboard = false
            }
            .sensoryFeedback(.success, trigger: model.send.successes)
            .sensoryFeedback(.error, trigger: model.send.failures)
            .sensoryFeedback(trigger: model.noticeCount) { _, _ in
                model.noticeIsRefusal ? SensoryFeedback.warning : SensoryFeedback.success
            }
            .sensoryFeedback(.selection, trigger: model.tab)
    }

    private var isCompact: Bool { verticalSizeClass == .compact }

    private var keyRoom: CGFloat { PanelTabBarMetrics(isCompact: isCompact).keyRoom }

    /// The keyboard takes the place of the bar.
    private var layout: some View {
        let features: [AppFeature] = AppFeatures.shown(for: model)
        let hasOwnStatus: Bool = features.first { $0.tab == model.tab }?.showsOwnStatus ?? true
        let showsStatus: Bool = !hasOwnStatus && !showsKeyboard && StatusLine.hasNews(model)
        // The status line lies between the screen and the bar, so the screen need not keep clear of the key.
        let rise: CGFloat = showsKeyboard || showsStatus ? 0 : keyRoom
        return VStack(spacing: 0) {
            screens(features)
                .environment(\.tabKeyRise, rise)
            if showsStatus {
                status
            }
            if !showsKeyboard {
                bar(features)
            }
        }
        .background(Panel.background.ignoresSafeArea())
    }

    // MARK: Screens

    private func screens(_ features: [AppFeature]) -> some View {
        ZStack {
            ForEach(features) { feature in
                if feature.tab == model.tab || opened.contains(feature.tab) {
                    screen(feature, isShown: feature.tab == model.tab)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func screen(_ feature: AppFeature, isShown: Bool) -> some View {
        // For a tab that does not show it is as if the app were not in front: nothing plays there.
        let phase: ScenePhase = isShown ? scenePhase : .inactive
        return feature.screen(model)
            .environment(\.scenePhase, phase)
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }

    // MARK: Status and tab bar

    /// How sending is going, for the tabs that do not say it themselves.
    private var status: some View {
        VStack(spacing: 0) {
            PanelLine()
            StatusLine(model: model, showsPlayKey: false)
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, keyRoom)
        }
        .background(Panel.background, ignoresSafeAreaEdges: .horizontal)
    }

    private func bar(_ features: [AppFeature]) -> some View {
        let tabs: [PanelTab] = features.map { feature in
            PanelTab(id: feature.tab.rawValue, title: feature.title, symbol: feature.symbol,
                     isSelected: feature.tab == model.tab, obstacle: feature.obstacle(model) ?? "")
        }
        return PanelTabBar(tabs: tabs, isCompact: isCompact, onTap: { id in choose(id) }) {
            SendKey(model: model)
        }
    }

    /// The model decides whether a tab may open. One that can not says why.
    /// A tap on the tab that shows closes what was opened on it, as in other apps.
    private func choose(_ id: String) {
        guard let feature = AppFeatures.shown(for: model).first(where: { $0.tab.rawValue == id }) else { return }
        if let reason = feature.obstacle(model) {
            model.say(reason, isRefusal: true)
        } else if feature.tab == model.tab {
            // Only the Create tab keeps its screens in the model.
            if feature.tab == .create && !model.path.isEmpty { model.path = [] }
        } else {
            model.show(feature.tab)
        }
    }
}
