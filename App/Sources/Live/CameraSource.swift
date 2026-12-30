import SwiftUI

extension LiveSourceModule {
    /// A part of the camera's picture.
    static let camera = LiveSourceModule(
        source: .camera,
        mode: AppModes.camera,
        title: "CAMERA",
        name: "Camera",
        spoken: "Live picture from the camera",
        knobs: [.liveZoom, .liveBrightness, .liveContrast, .liveLevels],
        display: { model, readout in
            let notes = PictureNotes(name: "Camera Picture", waiting: "Starting the camera.",
                                     caption: model.live.usesFront ? "FRONT CAMERA" : "BACK CAMERA")
            return AnyView(PictureDisplay(model: model, readout: readout, notes: notes))
        },
        extraKeyCount: 2,
        extraKeys: { AnyView(CameraKeys(model: $0)) },
        lowerRow: { AnyView(CameraLampKeys(model: $0)) },
        lowerRowExtra: { _ in 0 })
}

/// The keys of the camera: which of the two films, and holding the picture still.
struct CameraKeys: View {
    let model: LabModel

    var body: some View {
        let live: LiveController = model.live
        HStack(spacing: Panel.keySpacing) {
            PanelActionKey(title: "FLIP", name: live.usesFront ? "Use the Back Camera" : "Use the Front Camera", size: 10.5) {
                live.setFront(!live.usesFront)
            }
            PanelActionKey(title: "FREEZE", name: "Freeze the Picture", size: 10.5, isLit: live.isFrozen) {
                live.setFrozen(!live.isFrozen)
            }
        }
    }
}

/// The lamp keys of the camera: how the greys of its picture become light, and which way around it is.
struct CameraLampKeys: View {
    let model: LabModel

    var body: some View {
        let live: LiveController = model.live
        let look: LiveLook = live.look
        HStack(spacing: Panel.keySpacing) {
            LampKey(title: "AUTO", detail: look.auto ? "ON" : "OFF", isOn: look.auto) {
                live.edit { $0.auto.toggle() }
            }
            LampKey(title: "DITHER", detail: look.dither ? "ON" : "OFF", isOn: look.dither) {
                live.edit { $0.dither.toggle() }
            }
            LampKey(title: "INVERT", detail: look.invert ? "ON" : "OFF", isOn: look.invert) {
                live.edit { $0.invert.toggle() }
            }
            LampKey(title: "MIRROR", detail: look.mirror ? "ON" : "OFF", isOn: look.mirror) {
                live.edit { $0.mirror.toggle() }
            }
        }
    }
}
