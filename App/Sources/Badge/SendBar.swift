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
            if send.isSending {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(send.message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ProgressView(value: send.progress ?? 0)
                            .accessibilityLabel("Sending")
                    }
                    Button("Cancel", role: .cancel) { send.cancel() }
                        .buttonStyle(.bordered)
                }
                .frame(minHeight: 50)
            } else {
                status
                Button {
                    model.sendToBadge()
                } label: {
                    Text("Send to Badge")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityHint("Press the badge’s top button first so it shows the Bluetooth symbol. Sending replaces the messages on the badge.")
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
