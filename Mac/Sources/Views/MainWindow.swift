import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The one window: the badge, the firmware file, the state of the badge, and the button.
@MainActor
struct MainWindow: View {
    @Bindable var model: FlashModel
    @State private var isDropTarget = false

    /// The form does not report how tall its rows are, so it gets the height its rows need:
    /// one row without a file, four with one.
    private var formHeight: CGFloat { model.file == nil ? 280 : 400 }

    var body: some View {
        VStack(spacing: 0) {
            // A fixed size: the window takes its size from its content, and the badge alone has none.
            BadgeSign(model: model, isDropTarget: isDropTarget)
                .frame(width: 428, height: LEDMatrix.height(forWidth: 428))
                .padding(16)
            Form {
                FirmwareSection(model: model)
                BadgeSection(connection: model.connection)
            }
            .formStyle(.grouped)
            .frame(height: formHeight)
            Divider()
            FlashBar(model: model)
                .background(.bar)
        }
        .frame(width: 460)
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
private struct FirmwareSection: View {
    let model: FlashModel

    var body: some View {
        Section {
            if let file = model.file {
                LabeledContent {
                    chooseButton
                } label: {
                    HStack(spacing: 6) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                            .resizable()
                            .frame(width: 16, height: 16)
                            .accessibilityHidden(true)
                        Text(file.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                LabeledContent("Size") {
                    Text(Self.sizeText(file.size))
                        .monospacedDigit()
                }
                LabeledContent("For") {
                    if let board = file.board {
                        Text(board.name)
                    } else {
                        Text("Unknown board")
                            .foregroundStyle(.secondary)
                    }
                }
                LabeledContent("SHA-256") {
                    Text(String(file.sha256.prefix(16)) + "…")
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                        .help(file.sha256)
                        .contextMenu {
                            Button("Copy SHA-256") { Self.copy(file.sha256) }
                        }
                        .accessibilityLabel(file.sha256)
                }
            } else {
                LabeledContent {
                    chooseButton
                } label: {
                    Text("No file chosen")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Firmware")
        } footer: {
            footer
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var chooseButton: some View {
        Button("Choose…") { model.showChooser() }
            .disabled(model.isBusy)
    }

    @ViewBuilder
    private var footer: some View {
        if let error = model.fileError {
            Label(error, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        } else if let board = model.file?.board {
            Text("This file is for the \(board.name) badge. The wrong file leaves part of the display dark; flash the right one to fix it.")
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Take the file for your badge: USB-C or Micro USB.")
        }
    }

    static func sizeText(_ size: Int) -> String {
        size == 1 ? "1 byte" : "\(size.formatted(.number)) bytes"
    }

    private static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// What the Mac sees of the badge on USB.
@MainActor
private struct BadgeSection: View {
    let connection: BadgeConnection

    var body: some View {
        Section {
            LabeledContent {
                if case .running(let version?) = connection {
                    Text("Firmware \(version)")
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } label: {
                Label {
                    Text(title)
                        .foregroundStyle(connection == .none ? Color.secondary : Color.primary)
                } icon: {
                    // The words say the same as the color.
                    Image(systemName: "circle.fill")
                        .imageScale(.small)
                        .foregroundStyle(dot)
                        .accessibilityHidden(true)
                }
            }
        } header: {
            Text("Badge")
        } footer: {
            Text(explanation)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: String {
        switch connection {
        case .none: return "Not connected"
        case .running: return "Connected"
        case .flashingMode: return "In flashing mode"
        }
    }

    private var dot: Color {
        switch connection {
        case .none: return .secondary
        case .running: return .green
        case .flashingMode: return .orange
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
