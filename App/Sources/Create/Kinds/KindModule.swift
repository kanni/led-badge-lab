import SwiftUI

/// One kind of layer, with everything the Create tab needs to show and edit it.
/// A new kind is one more file with its module, and one more entry in `KindModules.all`.
struct KindModule {
    let kind: DesignKind
    /// As the panel letters it, such as "PATTERN".
    let title: String
    /// As VoiceOver says it, such as "Pattern".
    let name: String
    /// The SF Symbol on the layer's row in the drawer.
    let symbol: String
    /// A few words about what it is, which VoiceOver says where a layer is added.
    let note: String
    /// The list the arrows of the preset keys step through.
    let presets: [Preset]
    /// The knobs a layer of this kind shows, from left to right.
    let knobs: (Design) -> [KnobID]
    /// What the name display says for a layer that matches none of the presets.
    let ownName: (Design) -> String
    /// What the drawer calls a layer: the preset or shape it came from, or the text itself.
    let layerName: (Design) -> String
    /// The display, with the read-out of the knob that is being turned.
    let display: (LabModel, PanelState, Readout?) -> AnyView
    /// The row of keys below the display, for the height it gets.
    let keyRow: (LabModel, PanelState, CGFloat) -> AnyView
    /// The row of keys with lamps.
    let lampRow: (LabModel) -> AnyView
}

/// The kinds of layer the app has.
enum KindModules {
    static let all: [KindModule] = [PatternKind.module, SolidKind.module, TextKind.module]

    static func module(for kind: DesignKind) -> KindModule {
        for module in all where module.kind == kind {
            return module
        }
        return all[0]
    }
}
