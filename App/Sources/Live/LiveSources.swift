import SwiftUI

/// One thing the badge can follow on the Live tab: its names, its knobs, and the parts of the panel it brings.
/// A new source is a case of `LiveSource`, one more entry in `LiveSources.all`, and its feed in `LiveController`.
struct LiveSourceModule: Identifiable {
    let source: LiveSource
    /// The id of the mode that switches it off, from `AppModes`.
    let mode: String
    /// As the panel letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
    /// What VoiceOver says the badge shows.
    let spoken: String
    /// Its knobs, from left to right.
    let knobs: [KnobID]
    /// The display.
    let display: (LabModel, Readout?) -> AnyView
    /// The keys next to the source keys, such as FLIP and FREEZE, and how many they are,
    /// so that all keys of the row get one width.
    let extraKeyCount: Int
    let extraKeys: (LabModel) -> AnyView
    /// The row below the knobs.
    let lowerRow: (LabModel) -> AnyView
    /// The height the lower row takes beyond that of a row of lamp keys.
    let lowerRowExtra: (PanelMetrics) -> CGFloat

    var id: String { source.rawValue }
}

/// The sources of the Live tab. Each entry is written next to the views of its source.
enum LiveSources {
    static let all: [LiveSourceModule] = [.camera, .subtitles, .doom]

    static func module(for source: LiveSource) -> LiveSourceModule {
        all.first { $0.source == source } ?? all[0]
    }

    /// The sources that are switched on, in their order.
    static func shown(for model: LabModel) -> [LiveSourceModule] {
        let on: [LiveSource] = model.live.availableSources
        return all.filter { on.contains($0.source) }
    }
}
