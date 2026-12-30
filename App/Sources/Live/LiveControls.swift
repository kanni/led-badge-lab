import SwiftUI

/// The rows of controls of the Live screen, in the places of those of a design.
struct LiveControls: View {
    let model: LabModel
    let state: PanelState
    let metrics: PanelMetrics

    var body: some View {
        let module: LiveSourceModule = LiveSources.module(for: model.live.source)
        let lowerHeight: CGFloat = metrics.lampHeight + module.lowerRowExtra(metrics)
        VStack(spacing: metrics.spacing) {
            LiveSourceKeys(model: model)
                .frame(height: metrics.waveHeight)
            LiveKnobRow(model: model, state: state, knobSize: metrics.knobSize)
            module.lowerRow(model)
                .id(module.id)
                .frame(height: lowerHeight)
        }
    }
}

/// The key row of the Live screen: what the badge shows, and the keys that go with it.
/// With one source alone there is nothing to choose, and only its own keys show.
struct LiveSourceKeys: View {
    let model: LabModel

    var body: some View {
        let live: LiveController = model.live
        let shown: [LiveSourceModule] = LiveSources.shown(for: model)
        let module: LiveSourceModule = LiveSources.module(for: live.source)
        let choices: Int = shown.count > 1 ? shown.count : 0
        GeometryReader { proxy in
            HStack(spacing: Panel.keySpacing) {
                if choices > 0 {
                    sourceKeys(shown, live: live)
                        .frame(width: LiveSourceKeys.width(of: choices, among: choices + module.extraKeyCount, in: proxy.size.width))
                }
                module.extraKeys(model)
                    .id(module.id)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func sourceKeys(_ shown: [LiveSourceModule], live: LiveController) -> some View {
        let options: [ChoiceOption<LiveSource>] = shown.map { module in
            ChoiceOption<LiveSource>(value: module.source, title: module.title, name: module.name)
        }
        return ChoiceKeys<LiveSource>(options: options, selected: live.source, size: 10.5) { source in
            live.setSource(source)
        }
    }

    /// The width that `count` keys take in a row of `total` keys of one width.
    private static func width(of count: Int, among total: Int, in width: CGFloat) -> CGFloat {
        let all: CGFloat = CGFloat(max(total, 1))
        let one: CGFloat = (width - Panel.keySpacing * (all - 1)) / all
        return max(one * CGFloat(count) + Panel.keySpacing * CGFloat(count - 1), 0)
    }
}
