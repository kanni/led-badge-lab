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
        var functions = Presets.first.mixed(with: Presets.patterns[3].design)
        functions.kind = .pattern
        var text = Presets.first
        text.kind = .text
        text.x.text = "Hello ♥"
        state.kept = [8, 13, 6].map { KeptDesign(design: Presets.patterns[$0].design) }
            + [10, 3].map { KeptDesign(design: Presets.solids[$0].design) }
        state.kept[1].name = "Silk, slower"
        state.kept.insert(KeptDesign(art: Demo.layered(name: "Cube and hello")), at: 0)

        switch screen {
        case "home3d", "details3d", "movement", "look", "shapes", "library3d":
            state.design = solid
        case "details", "function", "scope", "output":
            state.design = functions
        case "text", "detailsText", "fonts", "libraryText":
            state.design = text
        case "textTwo":
            state.design = text
            state.design.x = Presets.texts[2].design.x.with(text: "LED LAB HELLO")
        case "layers", "drawerClosed", "drawerAdd", "share":
            state.art = Demo.layered(name: "")
            state.selected = 1
        case "textOnPattern":
            var back = Presets.patterns[5].design
            back.mix.dim = true
            var front = text
            front.x.text = "HELLO"
            front.x.move = .still
            state.art = Composition(layers: [back, front])
            state.selected = 1
        case "libraryEmpty":
            state.kept = []
        case "live":
            state.firmware = .lean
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
        case "details", "details3d", "detailsText": model.path = [.adjust]
        case "function": model.path = [.adjust, .function(1)]
        case "scope": model.path = [.adjust, .scope]
        case "output": model.path = [.adjust, .output]
        case "movement": model.path = [.adjust, .movement]
        case "look": model.path = [.adjust, .look]
        case "library", "library3d", "libraryText": model.showLibrary()
        case "libraryMine", "libraryEmpty": model.showLibrary(.mine)
        case "shapes": model.sheet = .shapes
        case "fonts": model.sheet = .fonts
        case "drawerClosed": model.setDrawer(open: false)
        case "drawerAdd": model.isAddingLayer = true
        case "share": model.sheet = .share
        case "settings": model.show(.settings)
        case "live": model.show(.live)
        case "sending": model.send.show(.working, "Sending 42%", progress: 0.42)
        case "done": model.send.show(.done, "All packets sent.")
        case "denied":
            model.send.show(.failed, "This app is not allowed to use Bluetooth. Tap Open Settings, turn Bluetooth on for LED Lab, then try again.",
                            canOpenSettings: true)
        default: break
        }
        return model
    }

    /// True for `-demo components`: the app shows the gallery of its components in place of its tabs.
    static var showsGallery: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-demo"), index + 1 < arguments.count else { return false }
        return arguments[index + 1] == "components"
    }

    /// Three layers: a dim pattern at the back, a cube, and a text in front.
    private static func layered(name: String) -> Composition {
        var back = Presets.patterns[5].design
        back.mix.dim = true
        let cube = Presets.first.mixed(with: Presets.solids[0].design)
        var words = Presets.first
        words.kind = .text
        words.x.text = "HI"
        words.x.move = .blink
        words.mix.blend = .invert
        var art = Composition(layers: [back, cube, words])
        art.setSpeed(cube.speed)
        if !name.isEmpty { art.name = name }
        return art
    }

    /// `-demoLandscape` turns the screen on its side, which the simulator's command line can not do.
    static func applyOrientation() {
        guard ProcessInfo.processInfo.arguments.contains("-demoLandscape"),
              let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
    }
}
#endif
