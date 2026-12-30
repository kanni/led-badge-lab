import SwiftUI

/// The send key: the one main key of the app, in the middle of the tab bar on every tab.
/// It acts on what the badge at the top of the screen shows. For a design that is sending it: while data is
/// on its way the key shows how far, and a tap cancels. On the Live tab it starts and stops the connection.
struct SendKey: View {
    let model: LabModel

    var body: some View {
        if model.isLive {
            liveKey
        } else {
            designKey
        }
    }

    private var designKey: some View {
        let send: SendController = model.send
        // After Live its connection takes a moment to end. Nothing can be sent until then.
        let isClosing: Bool = send.wantsLive
        let isSending: Bool = send.isSending && !isClosing
        // Before the first frames are drawn there is nothing to send.
        let canPress: Bool = isSending || (!isClosing && !model.frames.isEmpty)
        let hint: String = "Press the badge’s top button first so it shows the Bluetooth symbol. Sending replaces the messages on the badge."
        let rest: MainKeyLamp = send.phase == .done ? .on : .off
        return PanelMainKey(title: isSending ? "CANCEL" : "SEND",
                            name: isSending ? "Cancel Sending" : "Send to Badge",
                            value: isSending ? send.message : "",
                            hint: isSending ? "" : hint,
                            lamp: isSending ? .pulsing : rest,
                            progress: isSending ? (send.progress ?? 0) : nil) {
            if send.isSending {
                send.cancel()
            } else {
                model.sendToBadge()
            }
        }
        .disabled(!canPress)
    }

    private var liveKey: some View {
        let send: SendController = model.send
        let isShowing: Bool = send.isLive
        let isConnecting: Bool = send.isSending
        let isBusy: Bool = isShowing || isConnecting
        let canPress: Bool = isBusy || !model.live.availableSources.isEmpty
        let title: String = isShowing ? "STOP" : (isConnecting ? "CANCEL" : "START")
        let name: String = isShowing ? "Stop Live" : (isConnecting ? "Cancel Connecting" : "Start Live")
        let hint: String = "Press the badge’s Bluetooth button first. The badge shows the camera, what you say or the game until you stop."
        let lamp: MainKeyLamp = isShowing ? .on : (isConnecting ? .pulsing : .off)
        return PanelMainKey(title: title,
                            name: name,
                            value: isBusy ? send.message : "",
                            hint: isBusy ? "" : hint,
                            lamp: lamp) {
            if send.isSending || send.isLive {
                send.cancel()
            } else {
                send.startLive()
            }
        }
        .disabled(!canPress)
    }
}
