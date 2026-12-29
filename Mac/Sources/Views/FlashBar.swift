import SwiftUI

/// The one main action, with what is happening to it shown just above.
@MainActor
struct FlashBar: View {
    let model: FlashModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch model.phase {
            case .waiting:
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Waiting")
                        Text(model.statusText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("Cancel", role: .cancel) { model.cancelWaiting() }
                        .buttonStyle(.bordered)
                        .keyboardShortcut(.cancelAction)
                }
                .frame(minHeight: 50)
            case .flashing(let progress):
                // No button here: a flash that is interrupted leaves the badge without firmware.
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.statusText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let fraction = progress.fraction {
                        ProgressView(value: min(max(fraction, 0), 1))
                            .accessibilityLabel("Flashing")
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .accessibilityLabel("Flashing")
                    }
                }
                .frame(minHeight: 50)
            case .idle, .done, .failed:
                status
                Button {
                    model.flashTapped()
                } label: {
                    Text(model.buttonTitle)
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(model.file == nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .animation(.default, value: model.phaseKind)
    }

    @ViewBuilder
    private var status: some View {
        switch model.phase {
        case .done:
            Label(model.statusText, systemImage: "checkmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        default:
            Text(model.statusText)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
