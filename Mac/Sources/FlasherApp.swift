import AppKit
import SwiftUI

/// What the app was started with.
///
/// `--demo` flashes nothing and plays a badge that comes and goes, for trying the window without a badge.
/// `--demo-state=idle|file|waiting|flashing|done|failed` shows one state and stays there, for screenshots.
@MainActor
enum Launch {
    static let demoState: FlashModel.DemoState? = {
        let prefix = "--demo-state="
        for argument in ProcessInfo.processInfo.arguments where argument.hasPrefix(prefix) {
            return FlashModel.DemoState(rawValue: String(argument.dropFirst(prefix.count)))
        }
        return nil
    }()

    static let isLiveDemo = demoState == nil && ProcessInfo.processInfo.arguments.contains("--demo")

    /// True when the real badge is looked for on USB.
    static let usesBadge = demoState == nil && !isLiveDemo

    static let model: FlashModel = {
        if let state = demoState { return FlashModel.demo(state) }
        if isLiveDemo { return FlashModel.liveDemo() }
        return FlashModel(flasher: WchispFlasher())
    }()
}

@main
@MainActor
struct FlasherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var watcher = BadgeWatcher()
    @AppStorage("ledTint") private var ledTint = LEDTint.yellow

    var body: some Scene {
        Window("LED Badge Flasher", id: "main") {
            MainWindow(model: Launch.model)
                .modifier(DemoBadge(model: Launch.model, isOn: Launch.isLiveDemo))
                .environment(\.ledTint, ledTint)
                .onReceive(watcher.$connection) { connection in
                    if Launch.usesBadge { Launch.model.connectionChanged(connection) }
                }
                .onAppear {
                    if Launch.usesBadge { watcher.start() }
                }
        }
        .windowResizability(.contentSize)
        .commands {
            // One window only: "Open Firmware…" takes the place of "New Window".
            CommandGroup(replacing: .newItem) {
                Button("Open Firmware…") { Launch.model.showChooser() }
                    .keyboardShortcut("o", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environment(\.ledTint, ledTint)
        }
    }
}

/// Quits with the window, but never during a flash: a flash that is interrupted leaves the badge without firmware.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Started from a command line for a screenshot, the app would stay behind the others.
        if Launch.demoState != nil {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if Launch.model.blocksQuit {
            NSSound.beep()
            return .terminateCancel
        }
        return .terminateNow
    }
}

/// Plays the badge for `--demo`: it enters flashing mode a moment after the app starts to wait,
/// and runs the new firmware after the flash.
@MainActor
private struct DemoBadge: ViewModifier {
    let model: FlashModel
    let isOn: Bool

    func body(content: Content) -> some View {
        content.onChange(of: model.phaseKind) { _, kind in
            guard isOn else { return }
            switch kind {
            case .waiting:
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2.5))
                    if model.phase == .waiting { model.connectionChanged(.flashingMode) }
                }
            case .done:
                model.connectionChanged(.running(version: "8d41e07."))
            case .failed:
                model.connectionChanged(.none)
            case .idle, .flashing:
                break
            }
        }
    }
}
