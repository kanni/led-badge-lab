import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The one window: the badge, the firmware file, the state of the badge, and the flash key.
/// It is a dark panel in light and dark mode alike, built from the components of the iOS app.
@MainActor
struct MainWindow: View {
    @Bindable var model: FlashModel
    @State private var isDropTarget = false

    private static let width: CGFloat = 460

    var body: some View {
        let badgeWidth: CGFloat = Self.width - 2 * FlasherLook.margin
        VStack(spacing: 0) {
            // A fixed size: the window takes its size from its content, and the badge alone has none.
            BadgeSign(model: model, isDropTarget: isDropTarget)
                .frame(width: badgeWidth, height: BadgeSign.height(forWidth: badgeWidth))
                .padding(FlasherLook.margin)
            VStack(alignment: .leading, spacing: 16) {
                FirmwareGroup(model: model)
                BadgeGroup(connection: model.connection)
            }
            .padding(.horizontal, FlasherLook.margin)
            .padding(.bottom, FlasherLook.margin)
            PanelLine()
            FlashBar(model: model)
        }
        .frame(width: Self.width)
        .background(Panel.background)
        .preferredColorScheme(.dark)
        // The whole window takes a dropped file. The model ignores it while waiting or flashing.
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            Task { @MainActor in model.choose(url) }
            return true
        } isTargeted: { targeted in
            Task { @MainActor in isDropTarget = targeted && !model.isBusy }
        }
        .fileImporter(isPresented: $model.isChoosingFile,
                      allowedContentTypes: [UTType(filenameExtension: "bin") ?? .data]) { result in
            if case .success(let url) = result {
                Task { @MainActor in model.choose(url) }
            }
        }
        .background(WindowCloseLock(isLocked: model.blocksQuit))
    }
}

/// The chosen file and what is known about it.
@MainActor
private struct FirmwareGroup: View {
    let model: FlashModel

    var body: some View {
        SettingsGroup(title: "FIRMWARE", name: "Firmware", note: note) {
            VStack(spacing: 10) {
                HStack(spacing: Panel.keySpacing) {
                    FileReadout(name: model.file?.name)
                    PanelActionKey(title: "CHOOSE", name: "Choose Firmware", hint: "Opens the file chooser") {
                        model.showChooser()
                    }
                    .frame(width: 84)
                    .disabled(model.isBusy)
                }
                .frame(height: 40)
                if let file = model.file {
                    facts(file)
                        .padding(.horizontal, 4)
                }
            }
        }
    }

    private func facts(_ file: FirmwareFile) -> some View {
        VStack(spacing: 7) {
            FactRow("Size") {
                Text(Self.sizeText(file.size))
            }
            FactRow("For") {
                if let board = file.board {
                    Text(board.name)
                } else {
                    Text("Unknown board")
                        .foregroundStyle(Panel.dim)
                }
            }
            FactRow("SHA-256") {
                Text(String(file.sha256.prefix(16)) + "…")
                    .textSelection(.enabled)
                    .help(file.sha256)
                    .contextMenu {
                        Button("Copy SHA-256") { Self.copy(file.sha256) }
                    }
                    .accessibilityLabel(file.sha256)
            }
        }
    }

    private var note: Text {
        if let error = model.fileError {
            let warning: Text = Text("\(Image(systemName: "exclamationmark.triangle")) \(error)")
            return warning.foregroundStyle(FlasherLook.warning)
        }
        if let board = model.file?.board {
            return Text("This file is for the \(board.name) badge. The wrong file leaves part of the display dark; flash the right one to fix it.")
        }
        return Text("Take the file for your badge: USB-C or Micro USB.")
    }

    static func sizeText(_ size: Int) -> String {
        size == 1 ? "1 byte" : "\(size.formatted(.number)) bytes"
    }

    private static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The name of the chosen file as a read-out on black glass, like the name of a preset in the iOS app.
private struct FileReadout: View {
    /// Nil when no file is chosen.
    let name: String?
    @Environment(\.ledTint) private var tint

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        HStack(spacing: 7) {
            Image(systemName: "doc")
                .font(.system(size: 12, weight: .bold))
                .accessibilityHidden(true)
            Text(name ?? "NO FILE CHOSEN")
                .font(Panel.mono(12))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(name == nil ? Panel.dim : Panel.lit(tint))
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Panel.glass, in: shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Firmware File")
        .accessibilityValue(name ?? "No file chosen")
    }
}

/// What the Mac sees of the badge on USB.
@MainActor
private struct BadgeGroup: View {
    let connection: BadgeConnection

    var body: some View {
        SettingsGroup(title: "BADGE", name: "Badge", note: Text(explanation)) {
            HStack(spacing: 8) {
                // The words say the same as the lamp.
                PanelLamp(isOn: connection != .none)
                Text(title.uppercased())
                    .font(Panel.text(11))
                    .foregroundStyle(connection == .none ? Panel.dim : Panel.label)
                    .lineLimit(1)
                    .accessibilityLabel(Text(title))
                Spacer(minLength: 0)
                if case .running(let version?) = connection {
                    Text("FIRMWARE \(version)")
                        .font(Panel.mono(11, weight: .medium))
                        .foregroundStyle(Panel.dim)
                        .lineLimit(1)
                        .textSelection(.enabled)
                        .accessibilityLabel(Text("Firmware \(version)"))
                }
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 20)
        }
    }

    private var title: String {
        switch connection {
        case .none: return "Not connected"
        case .running: return "Connected"
        case .flashingMode: return "In flashing mode"
        }
    }

    private var explanation: String {
        switch connection {
        case .none:
            return "Connect the badge with a USB cable that carries data."
        case .running:
            return "Hold KEY2, the key next to the USB port, for 3 seconds to enter flashing mode. It lasts about ten seconds."
        case .flashingMode:
            return "Ready to flash."
        }
    }
}

/// Turns the close button off while the badge is being written. Command-W asks the same button,
/// so it is refused as well.
private struct WindowCloseLock: NSViewRepresentable {
    let isLocked: Bool

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ view: NSView, context: Context) {
        let locked = isLocked
        // The view may not be in its window yet.
        DispatchQueue.main.async { [weak view] in
            view?.window?.standardWindowButton(.closeButton)?.isEnabled = !locked
        }
    }
}
