import SwiftUI
import UIKit

/// The Settings tab: the one colour, the design of the app icon, the badge, how to send,
/// which modes the app shows, and what there is to read about the app.
/// The colour drives the LEDs, every light of the panel and the colour of the app icon.
///
/// The system knows which app icon is in use, so nothing about it is stored. Nothing is changed when
/// this screen opens: the icon only follows from the next change of the colour or the design, because
/// the system shows a message each time.
struct SettingsTab: View {
    let model: LabModel
    @Environment(\.scenePhase) private var scenePhase

    /// The design of the icon that is wanted. It follows the system when the screen opens.
    @State private var design = AppIconChoice.main.design
    /// The icon the system reports. Nil if this version does not know it.
    @State private var inUse: AppIconChoice?
    /// The icon to end up with, while the system is still busy with an earlier one.
    @State private var wanted: AppIconChoice?
    @State private var canSwitch = true
    @State private var hasLoaded = false
    @State private var isSwitching = false
    @State private var hasFailed = false

    init(model: LabModel) {
        self.model = model
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // The badge in the chosen colour.
                PreviewPanel(model: model, isActive: scenePhase == .active && model.tab == .settings, maxWidth: 300)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                PanelLine()
                ScrollView {
                    groups
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 14)
                }
            }
            .panelScreen("Settings")
        }
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            canSwitch = UIApplication.shared.supportsAlternateIcons
            refresh()
            if let current = inUse { design = current.design }
        }
        .alert("The App Icon Was Not Changed", isPresented: $hasFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The system did not accept the new icon. Try again in a moment.")
        }
    }

    private var groups: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "COLOR", name: "Color", note: colourNote) {
                ColourLampRow(selected: model.ledTint) { colour in
                    pick(colour: colour)
                }
            }
            SettingsGroup(title: "APP ICON", name: "App Icon", note: iconNote) {
                IconDesignRow(color: model.ledTint, selected: design) { choice in
                    pick(design: choice)
                }
                .disabled(!canSwitch)
            }
            SettingsGroup(title: "BADGE", name: "Badge", note: firmwareNote) {
                ChoiceKeys(options: firmwareOptions, selected: model.firmware, showsLamp: true) { value in
                    model.setFirmware(value)
                }
                .frame(height: 44)
            }
            SettingsGroup(title: "SENDING", name: "Sending", note: Text("Careful is slower. Use it if the badge shows garbled frames.")) {
                ChoiceKeys(options: sendingOptions, selected: model.careful, showsLamp: true) { value in
                    model.setCareful(value)
                }
                .frame(height: 44)
            }
            SettingsGroup(title: "MODES", name: "Modes", note: Text("A mode that is off shows nowhere in the app. Live needs the custom firmware.")) {
                modes
            }
            SettingsGroup(title: "ABOUT", name: "About", note: Text(versionText)) {
                about
            }
        }
    }

    private var firmwareOptions: [ChoiceOption<Firmware>] {
        [ChoiceOption(value: Firmware.original, title: "ORIGINAL", name: "Original Firmware"),
         ChoiceOption(value: Firmware.lean, title: "CUSTOM", name: "Custom Firmware")]
    }

    private var sendingOptions: [ChoiceOption<Bool>] {
        [ChoiceOption(value: false, title: "FAST", name: "Fast"),
         ChoiceOption(value: true, title: "CAREFUL", name: "Careful")]
    }

    // MARK: Modes

    /// The modes that are a source of the Live tab.
    private static let liveSources: [String] = [AppModes.camera, AppModes.subtitles, AppModes.doom]

    private var modes: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(AppModes.all) { mode in
                PanelSwitchRow(title: mode.title, name: mode.name, note: mode.note, isOn: model.isEnabled(mode.id)) { on in
                    model.setMode(mode.id, enabled: on)
                }
                .disabled(!canSwitchMode(mode.id))
            }
        }
    }

    /// The sources of Live can only be switched while Live itself is on, and one of them stays on.
    private func canSwitchMode(_ id: String) -> Bool {
        guard SettingsTab.liveSources.contains(id) else { return true }
        guard model.isEnabled(AppModes.live) else { return false }
        guard model.isEnabled(id) else { return true }
        let on: [String] = SettingsTab.liveSources.filter { model.isEnabled($0) }
        return on.count > 1
    }

    // MARK: About

    private var versionText: String {
        let info: [String: Any] = Bundle.main.infoDictionary ?? [:]
        let version: String = info["CFBundleShortVersionString"] as? String ?? ""
        let build: String = info["CFBundleVersion"] as? String ?? ""
        return "LED Lab \(version) (\(build))"
    }

    private static let hasDoomLicense: Bool = !LicenseScreen.text(of: "DoomLicense").isEmpty

    private var about: some View {
        VStack(spacing: Panel.keySpacing) {
            NavigationLink {
                FontLicensesScreen()
            } label: {
                PanelLinkLabel(title: "FONT LICENSES")
            }
            .buttonStyle(PanelKeyStyle())
            .frame(height: 44)
            .accessibilityLabel(Text("Font Licenses"))
            // The licence of the game comes with the app as a text file.
            if SettingsTab.hasDoomLicense {
                NavigationLink {
                    LicenseScreen(title: "Doom License", resource: "DoomLicense")
                } label: {
                    PanelLinkLabel(title: "DOOM LICENSE")
                }
                .buttonStyle(PanelKeyStyle())
                .frame(height: 44)
                .accessibilityLabel(Text("Doom License"))
            }
            NavigationLink {
                ComponentGallery()
            } label: {
                PanelLinkLabel(title: "COMPONENTS")
            }
            .buttonStyle(PanelKeyStyle())
            .frame(height: 44)
            .accessibilityLabel(Text("Components"))
            .accessibilityHint(Text("Shows every control the app is drawn with"))
        }
    }

    private var firmwareNote: Text {
        if model.firmware == .lean {
            return Text("Custom is the lean firmware: animations of up to 1395 frames, 16 shades for each LED, and Live, which shows the camera on the badge. The app sets this itself when it connects to a badge.")
        }
        return Text("Original is the firmware the badge came with: animations of up to 40 frames, on and off. The app sets this itself when it connects to a badge.")
    }

    private var colourNote: Text {
        Text("One color for the LEDs, the lights of the panel and the app icon. It only changes how the app draws the badge. The LEDs on the badge keep their own color.")
    }

    private var iconNote: Text {
        if !canSwitch {
            return Text("The app icon cannot be changed on this device.")
        }
        // After an update the icon may still have the colour that was chosen for it alone.
        if let current = inUse, !isSwitching, !isDemo, current != AppIconChoice(design: design, color: model.ledTint) {
            let name: String = current.color.name
            return Text("The icon on the Home Screen is still \(name). Tap a design to give it the color above.")
        }
        return Text("The icon takes the color above. iOS confirms each change with a message.")
    }

    // MARK: Changes

    /// Screenshots and demos must not meet the system's message.
    private var isDemo: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo")
    }

    private func pick(colour: LEDTint) {
        guard colour != model.ledTint else { return }
        model.setLEDTint(colour)
        want(AppIconChoice(design: design, color: colour))
    }

    /// A tap on the design in use still counts while the icon has another colour: that is how to bring it in line.
    private func pick(design choice: AppIconDesign) {
        let target = AppIconChoice(design: choice, color: model.ledTint)
        guard choice != design || inUse != target else { return }
        design = choice
        want(target)
    }

    /// Asks the system for the icon, unless it is in use already. One request at a time:
    /// a choice made while the system is busy is taken up when it is done.
    private func want(_ choice: AppIconChoice) {
        guard canSwitch, !isDemo else { return }
        wanted = choice
        guard !isSwitching else { return }
        isSwitching = true
        Task { @MainActor in
            var last: AppIconChoice? = nil
            while let next = wanted, next != last {
                last = next
                if AppIconChoice(alternateName: UIApplication.shared.alternateIconName) == next { continue }
                do {
                    try await UIApplication.shared.setAlternateIconName(next.alternateName)
                } catch {
                    hasFailed = true
                    break
                }
            }
            wanted = nil
            isSwitching = false
            refresh()
            // After a failure the design shown is the one the icon really has.
            if hasFailed, let current = inUse { design = current.design }
        }
    }

    private func refresh() {
        inUse = AppIconChoice(alternateName: UIApplication.shared.alternateIconName)
    }
}
