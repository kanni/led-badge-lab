#if DEBUG
import Foundation
import UIKit

/// For screenshots in development builds only: `-demo <screen>` opens the app on one screen
/// with fixed content and without touching the saved designs. Release builds do not contain this.
enum Demo {
    static func model() -> LabModel? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-demo"), index + 1 < arguments.count else { return nil }
        let screen = arguments[index + 1]

        var state = AppState()
        let solid = Presets.first.mixed(with: Presets.solids[0].design)
        var layered = Presets.first.mixed(with: Presets.patterns[3].design)
        layered.kind = .pattern
        state.kept = [8, 13, 6].map { KeptDesign(design: Presets.patterns[$0].design) }
            + [10, 3].map { KeptDesign(design: Presets.solids[$0].design) }
        state.kept[1].name = "Silk, slower"

        switch screen {
        case "home3d", "adjust3d", "advanced3d", "movement", "look", "shapes", "presets3d":
            state.design = solid
        case "advanced", "layer", "scope", "output":
            state.design = layered
        case "text", "adjustText", "fonts", "presetsText":
            state.design.kind = .text
            state.design.x.text = "Hello ♥"
        case "textTwo":
            state.design.kind = .text
            state.design.x = Presets.texts[2].design.x.with(text: "LED LAB HELLO")
        case "designs-empty":
            state.kept = []
        case "red", "green", "blue", "purple", "white":
            state.ledTint = LEDTint(rawValue: screen) ?? .yellow
        case "still":
            state.design.g.still = 1
            state.design.g.at = 0.3
        case "done":
            state.hasSent = true
        default:
            break
        }

        let store = Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("demo-" + UUID().uuidString))
        let model = LabModel(store: store, state: state, migrates: false)
        if arguments.contains("-demoPaused") { model.setPlaying(false) }

        switch screen {
        case "adjust", "adjust3d", "adjustText": model.path = [.adjust]
        case "advanced", "advanced3d": model.path = [.advanced]
        case "layer": model.path = [.advanced, .layer(1)]
        case "scope": model.path = [.advanced, .scope]
        case "output": model.path = [.advanced, .output]
        case "movement": model.path = [.advanced, .movement]
        case "look": model.path = [.advanced, .look]
        case "presets", "presets3d", "presetsText": model.sheet = .presets
        case "shapes": model.sheet = .shapes
        case "fonts": model.sheet = .fonts
        case "designs", "designs-empty": model.sheet = .designs
        case "settings": model.sheet = .settings
        case "sending": model.send.show(.working, "Sending 42%", progress: 0.42)
        case "done": model.send.show(.done, "All packets sent.")
        case "denied":
            model.send.show(.failed, "This app is not allowed to use Bluetooth. Tap Open Settings, turn Bluetooth on for LED Lab, then try again.",
                            canOpenSettings: true)
        default: break
        }
        return model
    }

    /// `-demoLandscape` turns the screen on its side, which the simulator's command line can not do.
    static func applyOrientation() {
        guard ProcessInfo.processInfo.arguments.contains("-demoLandscape"),
              let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
    }
}
#endif
