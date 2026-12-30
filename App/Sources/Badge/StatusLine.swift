import SwiftUI

/// What the status line says, worked out in one place.
private struct StatusContent {
    var symbol: String?
    var text: String
    /// Outcomes and warnings are lettered brighter than plain facts.
    var isStrong = false
    var lines = 1
}

/// One line at the bottom of a screen: how sending is going, a confirmation, a warning about the design, or its facts.
/// On the Live tab it says what the badge follows.
struct StatusLine: View {
    let model: LabModel
    /// The reminder about the badge's button, until something has been sent once.
    var showsHint = true
    /// The key that plays and pauses the preview.
    var showsPlayKey = true

    /// True while there is more to say than facts about the design: sending, how it ended, or a confirmation.
    static func hasNews(_ model: LabModel) -> Bool {
        model.send.phase != .idle || !model.notice.isEmpty
    }

    private var content: StatusContent {
        let send: SendController = model.send
        switch send.phase {
        case .working:
            return StatusContent(symbol: nil, text: send.message, isStrong: true, lines: 2)
        case .live:
            let rate: Int = send.liveRate
            let pace: String = rate == 1 ? "1 frame a second" : "\(rate) frames a second"
            return StatusContent(symbol: "dot.radiowaves.left.and.right", text: "Live on the badge · " + pace, isStrong: true)
        case .done, .failed, .idle:
            break
        }
        // A notice is the newest thing to say and goes away by itself, so it comes before an outcome.
        if !model.notice.isEmpty {
            return StatusContent(symbol: model.noticeIsRefusal ? "info.circle" : "checkmark", text: model.notice, isStrong: true, lines: 2)
        }
        switch send.phase {
        case .done:
            return StatusContent(symbol: "checkmark.circle.fill", text: send.message, isStrong: true, lines: 2)
        case .failed:
            return StatusContent(symbol: "exclamationmark.triangle.fill", text: send.message, isStrong: true, lines: 4)
        case .idle, .working, .live:
            break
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
            PanelActionKey(title: "OPEN SETTINGS", name: "Open Settings", size: 8.5) {
                model.send.openSettings()
            }
            .frame(width: 96, height: 24)
        }
    }

    private var playName: String {
        model.isPlaying ? "Pause Preview" : "Play Preview"
    }

    @ViewBuilder
    private var playKey: some View {
        // All layers play in one loop, so one key holds them all.
        if showsPlayKey && !model.art.isStill && !model.isLive {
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
