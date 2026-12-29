import SwiftUI

/// What the status line says, worked out in one place.
private struct StatusContent {
    var symbol: String?
    var text: String
    /// Outcomes and warnings are lettered brighter than plain facts.
    var isStrong = false
    var lines = 1
}

/// One line above the bottom keys: how sending is going, a confirmation, a warning about the design, or its facts.
struct StatusLine: View {
    let model: LabModel
    /// The reminder about the badge's button, until something has been sent once.
    var showsHint = true

    private var content: StatusContent {
        let send: SendController = model.send
        switch send.phase {
        case .working:
            return StatusContent(symbol: nil, text: send.message, isStrong: true, lines: 2)
        case .live:
            let rate: Int = send.liveRate
            let pace: String = rate == 1 ? "1 frame a second" : "\(rate) frames a second"
            return StatusContent(symbol: "dot.radiowaves.left.and.right", text: "Live on the badge · " + pace, isStrong: true)
        case .done:
            return StatusContent(symbol: "checkmark.circle.fill", text: send.message, isStrong: true, lines: 2)
        case .failed:
            return StatusContent(symbol: "exclamationmark.triangle.fill", text: send.message, isStrong: true, lines: 4)
        case .idle:
            break
        }
        if !model.notice.isEmpty {
            return StatusContent(symbol: "checkmark", text: model.notice, isStrong: true, lines: 2)
        }
        if model.isLive {
            if let problem = model.live.problem {
                return StatusContent(symbol: "exclamationmark.triangle", text: problem, isStrong: true, lines: 3)
            }
            let what: String = model.live.source == .subtitles ? "The badge shows what you say." : "The badge shows the part in the frame."
            return StatusContent(symbol: nil, text: "Press the badge’s Bluetooth button, then START. " + what, lines: 2)
        }
        if let warning = model.info.warning {
            return StatusContent(symbol: "exclamationmark.triangle", text: warning, isStrong: true, lines: 2)
        }
        if !model.hasSent && showsHint {
            return StatusContent(symbol: nil, text: "Press the badge’s top button so it shows the Bluetooth symbol. Sending replaces the messages on it.",
                                 lines: 2)
        }
        return StatusContent(symbol: nil, text: model.info.text)
    }

    var body: some View {
        let now: StatusContent = content
        HStack(alignment: .center, spacing: 6) {
            if let symbol = now.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Panel.label)
                    .accessibilityHidden(true)
            }
            Text(now.text)
                .font(Panel.text(10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(now.isStrong ? Panel.label : Panel.dim)
                .lineLimit(now.lines)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            settingsKey
            playKey
        }
        .frame(minHeight: 22)
    }

    @ViewBuilder
    private var settingsKey: some View {
        if model.send.phase == .failed && model.send.canOpenSettings {
            Button {
                model.send.openSettings()
            } label: {
                Text("OPEN SETTINGS")
                    .font(Panel.text(8.5))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
            }
            .buttonStyle(PanelKeyStyle())
            .frame(width: 96, height: 24)
            .accessibilityLabel(Text("Open Settings"))
        }
    }

    private var playName: String {
        model.isPlaying ? "Pause Preview" : "Play Preview"
    }

    @ViewBuilder
    private var playKey: some View {
        if !model.design.isStill && !model.isLive {
            Button {
                model.setPlaying(!model.isPlaying)
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Panel.label)
                    .frame(width: 40, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(playName))
        }
    }
}

/// The bottom row: what to make, and the one key that sends.
struct BottomKeys: View {
    let model: LabModel
    /// On a wide screen the send key sits under the display instead.
    var showsSend = true
    @Environment(\.ledTint) private var tint

    var body: some View {
        HStack(spacing: Panel.keySpacing) {
            kindKey("PATTERN", name: "Pattern", kind: .pattern)
            kindKey("3D", name: "3D", kind: .solid)
            kindKey("TEXT", name: "Text", kind: .text)
            // Only the lean firmware shows frames as they come.
            if model.firmware == .lean {
                liveKey
            }
            if showsSend {
                SendKey(model: model)
            }
        }
    }

    private var liveKey: some View {
        let isCurrent: Bool = model.isLive
        return Button {
            model.setLive(true)
        } label: {
            Text("LIVE")
                .font(Panel.text(9.5))
                .foregroundStyle(isCurrent ? Panel.lit(tint) : Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle(isLit: isCurrent))
        .frame(maxWidth: showsSend ? 56 : CGFloat.infinity)
        .accessibilityLabel(Text("Live"))
        .accessibilityHint(Text("Shows the camera, what you say or the game Doom on the badge"))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text("Live")
        }
    }

    private func kindKey(_ title: String, name: String, kind: DesignKind) -> some View {
        let isCurrent: Bool = model.design.kind == kind && !model.isLive
        return Button {
            model.setKind(kind)
        } label: {
            Text(title)
                .font(Panel.text(9.5))
                .foregroundStyle(isCurrent ? Panel.lit(tint) : Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle(isLit: isCurrent))
        .frame(maxWidth: showsSend ? 56 : CGFloat.infinity)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}

/// The send key with its link lamp. While data is on its way it shows how far, and a tap cancels.
struct SendKey: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let send: SendController = model.send
        let isSending: Bool = send.isSending
        // On the Live screen the same key starts and stops the connection that shows the camera.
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
