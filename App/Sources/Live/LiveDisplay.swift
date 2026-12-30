import SwiftUI

/// The badge on the Live screen: what the source's picture looks like on the LEDs, as it goes out.
struct LiveBadge: View {
    let model: LabModel

    var body: some View {
        LEDMatrix(frame: nil, shades: model.live.shades)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Badge Preview")
            .accessibilityValue(LiveSources.module(for: model.live.source).spoken)
            .accessibilityAddTraits(.isImage)
    }
}

/// The display of the Live screen: the picture of the camera or of the game, or what was said.
struct LiveDisplay: View {
    let model: LabModel
    var readout: Readout?

    var body: some View {
        let module: LiveSourceModule = LiveSources.module(for: model.live.source)
        module.display(model, readout)
            .id(module.id)
    }
}
