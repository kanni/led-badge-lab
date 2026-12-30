import SwiftUI

/// The one main action, with what is happening to it shown just above.
@MainActor
struct FlashBar: View {
    let model: FlashModel
    @Environment(\.ledTint) private var tint

    /// The height of the flash key. The other states take as much room, so that the window keeps its size.
    private static let keyHeight: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch model.phase {
            case .waiting:
                HStack(spacing: 10) {
                    PanelLamp(isOn: true)
                    StatusLine(text: model.statusText)
                    Spacer(minLength: 0)
                    PanelActionKey(title: "CANCEL", name: "Cancel") {
                        model.cancelWaiting()
                    }
                    .frame(width: 84, height: 40)
                    .keyboardShortcut(.cancelAction)
                }
                .frame(minHeight: Self.keyHeight)
            case .flashing(let progress):
                // No key here: a flash that is interrupted leaves the badge without firmware.
                VStack(alignment: .leading, spacing: 8) {
                    StatusLine(text: model.statusText)
                    FlashMeter(fraction: progress.fraction)
                }
                .frame(minHeight: Self.keyHeight)
            case .idle, .done, .failed:
                status
                PanelActionKey(title: model.buttonTitle.uppercased(), name: model.buttonTitle, size: 15, isLight: true) {
                    model.flashTapped()
                }
                .frame(height: Self.keyHeight)
                .keyboardShortcut(.defaultAction)
                .disabled(model.file == nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, FlasherLook.margin)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .animation(.default, value: model.phaseKind)
    }

    @ViewBuilder
    private var status: some View {
        switch model.phase {
        case .done:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Panel.lit(tint))
                    .accessibilityHidden(true)
                StatusLine(text: model.statusText, color: Panel.label)
            }
        case .failed(let message):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(FlasherLook.warning)
                    .accessibilityHidden(true)
                StatusLine(text: message, color: FlasherLook.warning)
                    .textSelection(.enabled)
            }
        default:
            StatusLine(text: model.statusText)
        }
    }
}

/// How far the flash is: a bar in the LED colour in a dark slot. The slot is empty while the share is not known;
/// the badge above then shows a block that moves.
private struct FlashMeter: View {
    /// From 0 to 1, or nil if not known.
    let fraction: Double?
    @Environment(\.ledTint) private var tint

    private static let height: CGFloat = 8

    /// The share that is drawn, from 0 to 1.
    private var share: Double {
        guard let fraction = fraction, fraction.isFinite else { return 0 }
        return min(max(fraction, 0), 1)
    }

    private var spoken: String {
        fraction == nil ? "Starting" : "\(Int((share * 100).rounded())) percent"
    }

    var body: some View {
        GeometryReader { proxy in
            let lit: CGFloat = max(Self.height, proxy.size.width * CGFloat(share))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.black.opacity(0.6))
                if share > 0 {
                    Capsule()
                        .fill(tint.color(white: 0.25))
                        .frame(width: lit)
                        .shadow(color: tint.on.opacity(0.8), radius: 3)
                }
                Capsule()
                    .strokeBorder(Panel.keyEdge, lineWidth: 1)
            }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Flashing")
        .accessibilityValue(spoken)
    }
}
