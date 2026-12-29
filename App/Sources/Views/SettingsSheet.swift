import SwiftUI
import UIKit

/// What is set once and then left alone: the one colour, the design of the app icon and how to send.
/// The colour drives the LEDs, every light of the panel and the colour of the app icon.
///
/// The system knows which app icon is in use, so nothing about it is stored. Nothing is changed when
/// this screen opens: the icon only follows from the next change of the colour or the design, because
/// the system shows a message each time.
struct SettingsSheet: View {
    let model: LabModel
    @Environment(\.dismiss) private var dismiss
    // Opens in full. Pulled down to half, it shows the preview in the chosen colour.
    @State private var detent = PresentationDetent.large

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

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: 40)
                .padding(.horizontal, 10)
                .padding(.top, 18)
                .padding(.bottom, 8)
            Rectangle()
                .fill(Color.black.opacity(0.6))
                .frame(height: 1)
            ScrollView {
                groups
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 14)
            }
        }
        .background(Panel.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground(Panel.background)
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

    private var header: some View {
        HStack(spacing: Panel.keySpacing) {
            Text("SETTINGS")
                .font(Panel.text(12))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .accessibilityLabel(Text("Settings"))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
            Button {
                dismiss()
            } label: {
                Text("DONE")
                    .font(Panel.text(11))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(PanelKeyStyle())
            .frame(width: 64)
            .accessibilityLabel(Text("Done"))
            .accessibilityShowsLargeContentViewer {
                Text("Done")
            }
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
                FirmwareKeys(firmware: model.firmware) { value in
                    model.setFirmware(value)
                }
            }
            SettingsGroup(title: "SENDING", name: "Sending", note: Text("Careful is slower. Use it if the badge shows garbled frames.")) {
                SendingKeys(careful: model.careful) { value in
                    model.setCareful(value)
                }
            }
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
