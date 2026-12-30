import SwiftUI

/// The send key with its link lamp. While data is on its way it shows how far, and a tap cancels.
struct SendKey: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let send: SendController = model.send
        let isSending: Bool = send.isSending
        // On the Live tab the same key starts and stops the connection that shows the camera.
        let forLive: Bool = model.isLive
        let isShowing: Bool = send.isLive
        var title: String = isSending ? "CANCEL" : "SEND"
        var name: String = isSending ? "Cancel Sending" : "Send to Badge"
        var hint: String = isSending ? "" : "Press the badge’s top button first so it shows the Bluetooth symbol. Sending replaces the messages on the badge."
        if forLive {
            title = isShowing ? "STOP" : (isSending ? "CANCEL" : "START")
            name = isShowing ? "Stop Live" : (isSending ? "Cancel Connecting" : "Start Live")
            hint = isShowing || isSending ? "" : "Press the badge’s Bluetooth button first. The badge shows the camera, what you say or the game until you stop."
        }
        let value: String = isSending || isShowing ? send.message : ""
        let lampOn: Bool = isSending || isShowing || (!forLive && send.phase == .done)
        return Button {
            if send.isSending || send.isLive {
                send.cancel()
            } else if model.isLive {
                send.startLive()
            } else {
                model.sendToBadge()
            }
        } label: {
            HStack(spacing: 8) {
                lamp(isOn: lampOn)
                Text(title)
                    .font(Panel.text(15, weight: .heavy))
                    .foregroundStyle(Panel.sendText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if isSending && !forLive {
                    progressBar(send.progress ?? 0)
                }
            }
        }
        .buttonStyle(PanelKeyStyle(isLight: true))
        .accessibilityLabel(Text(name))
        .accessibilityValue(Text(value))
        .accessibilityHint(Text(hint))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }

    /// The link lamp: a dark socket that is filled with light while sending and after a send that worked.
    private func lamp(isOn: Bool) -> some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.85))
            if isOn {
                Circle()
                    .fill(tint.color(white: 0.2))
                    .padding(2.5)
                    .shadow(color: tint.on, radius: 2)
            } else {
                Circle()
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                    .padding(3)
            }
        }
        .frame(width: 13, height: 13)
        .accessibilityHidden(true)
    }

    /// How much has been sent, as a bar in the LED colour in a dark slot, so that it shows on the light key in every colour.
    private func progressBar(_ share: Double) -> some View {
        let part: CGFloat = CGFloat(min(max(share, 0), 1))
        return ZStack {
            Capsule()
                .fill(Color.black.opacity(0.85))
            Capsule()
                .fill(tint.on)
                .padding(1)
                .scaleEffect(x: part, y: 1, anchor: .leading)
        }
        .frame(height: 6)
        .padding(.horizontal, 10)
        .padding(.bottom, 5)
        .accessibilityHidden(true)
    }
}
