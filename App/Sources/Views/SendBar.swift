import SwiftUI

/// The one main action, with what is happening to it shown just above.
struct SendBar: View {
    let model: LabModel
    /// The reminder about the badge's button shows on the first screen only, and not in very large text,
    /// where it would cover the controls. VoiceOver hears it as the button's hint.
    var showsHint = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let send = model.send
        VStack(alignment: .leading, spacing: 8) {
            if send.isLive {
                HStack(spacing: 12) {
                    Label("Live: the badge shows this preview.", systemImage: "dot.radiowaves.left.and.right")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Stop") { send.stopLive() }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Stop Live Mode")
                }
                .frame(minHeight: 50)
            } else if send.isSending {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(send.message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if send.isForLive {
                            ProgressView()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel("Connecting")
                        } else {
                            ProgressView(value: send.progress ?? 0)
                                .accessibilityLabel("Sending")
                        }
                    }
                    Button("Cancel", role: .cancel) { send.cancel() }
                        .buttonStyle(.bordered)
                }
                .frame(minHeight: 50)
            } else {
                status
                HStack(spacing: 10) {
                    Button {
                        model.sendToBadge()
                    } label: {
                        Text("Send to Badge")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Press the badge’s top button first so it shows the Bluetooth symbol. Sending replaces the messages on the badge.")
                    Button {
                        model.startLive()
                    } label: {
                        if dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: "dot.radiowaves.left.and.right")
                        } else {
                            Label("Live", systemImage: "dot.radiowaves.left.and.right")
                        }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Live Mode")
                    .accessibilityHint("Shows the preview on the badge while you change it, and stores nothing. Needs the open firmware on the badge.")
                }
                .controlSize(.large)
            }
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .animation(.default, value: send.phase)
    }

    @ViewBuilder
    private var status: some View {
        let send = model.send
        if send.phase == .done || send.phase == .failed {
            HStack(alignment: .firstTextBaseline) {
                Label(send.message, systemImage: send.phase == .done ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(send.phase == .done ? Color.primary : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if send.canOpenSettings {
                    Button("Open Settings") { send.openSettings() }
                        .font(.footnote.weight(.semibold))
                }
            }
        } else if !model.notice.isEmpty {
            Label(model.notice, systemImage: "checkmark")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if !model.hasSent && showsHint && !dynamicTypeSize.isAccessibilitySize {
            Text("Press the badge’s top button so it shows the Bluetooth symbol. Sending replaces the messages on it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
