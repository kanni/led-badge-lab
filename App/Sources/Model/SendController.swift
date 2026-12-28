import Combine
import Foundation
import Observation
import UIKit

/// Sends finished badge data and tells the screen how it is going.
@Observable
final class SendController {
    enum Phase: Equatable {
        case idle
        case working
        /// The badge shows the preview as it plays.
        case live
        case done
        case failed
    }

    private(set) var phase = Phase.idle
    private(set) var message = ""
    /// 0 to 1 once packets are on their way, nil before that.
    private(set) var progress: Double?
    private(set) var canOpenSettings = false
    /// True while `working` or `live` is about live mode and not about sending a design.
    private(set) var isForLive = false
    /// Counts up so that the screen can give a haptic tap for each outcome.
    private(set) var successes = 0
    private(set) var failures = 0

    let sender = BadgeSender()
    @ObservationIgnored var onSuccess: (() -> Void)?
    /// Called with true when live mode starts and with false when it ends.
    @ObservationIgnored var onLiveChange: ((Bool) -> Void)?
    @ObservationIgnored private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    @ObservationIgnored private var observer: NSObjectProtocol?

    var isSending: Bool { phase == .working }
    var isLive: Bool { phase == .live }

    init() {
        sender.onEvent = { [weak self] event in
            self?.handle(event)
        }
        observer = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.appDidEnterBackground()
        }
    }

    deinit {
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// `bytes` must come from `Export.encode`, which enforces the size limit. It is checked once more here.
    func send(_ bytes: [UInt8], careful: Bool) {
        guard !sender.isBusy else { return }
        if let problem = BadgePacket.problem(with: bytes) {
            fail(problem)
            return
        }
        phase = .working
        isForLive = false
        message = "Looking for your badge."
        progress = nil
        canOpenSettings = false
        UIApplication.shared.isIdleTimerDisabled = true // Keep the screen on while sending.
        _ = sender.start(bytes, careful: careful)
    }

    /// Connects to the badge and keeps the connection, so that `showLive` can send frames.
    func startLive() {
        guard !sender.isBusy else { return }
        phase = .working
        isForLive = true
        message = "Looking for your badge."
        progress = nil
        canOpenSettings = false
        UIApplication.shared.isIdleTimerDisabled = true // Live mode only runs while the app is open.
        _ = sender.startLive()
    }

    func stopLive() {
        sender.stopLive()
    }

    func showLive(_ frame: Frame) {
        sender.showLive(frame)
    }

    func fail(_ text: String) {
        phase = .failed
        message = text
        progress = nil
        canOpenSettings = false
        failures += 1
    }

    func cancel() {
        sender.cancel()
    }

    /// Clears a finished message, for example when the design changes.
    func clear() {
        guard phase == .done || phase == .failed else { return }
        phase = .idle
        message = ""
        progress = nil
        canOpenSettings = false
    }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func handle(_ event: BadgeSender.Event) {
        switch event {
        case .status(let text):
            message = text
            if text.hasPrefix("Sending "), let percent = Int(text.dropFirst(8).dropLast()) {
                progress = Double(percent) / 100
            }
        case .live:
            phase = .live
            message = ""
            progress = nil
            onLiveChange?(true)
        case .liveEnded:
            ended()
            phase = .idle
            message = ""
            progress = nil
        case .done(let text):
            ended()
            phase = .done
            message = text
            progress = nil
            successes += 1
            onSuccess?()
        case .failed(let code, let text):
            ended()
            phase = .failed
            message = text
            progress = nil
            canOpenSettings = code == "denied" || code == "off"
            if code != "cancelled" { failures += 1 }
        }
    }

    private func ended() {
        if isForLive {
            isForLive = false
            onLiveChange?(false)
        }
        UIApplication.shared.isIdleTimerDisabled = false
        endBackgroundTask()
    }

    #if DEBUG
    /// Puts the bar into a state for a screenshot, without a badge.
    func show(_ phase: Phase, _ message: String, progress: Double? = nil, canOpenSettings: Bool = false) {
        self.phase = phase
        self.message = message
        self.progress = progress
        self.canOpenSettings = canOpenSettings
    }
    #endif

    // MARK: Background

    private func appDidEnterBackground() {
        guard sender.isBusy else { return }
        if isForLive {
            // Time to tell the badge that live mode is over, so that it does not keep the last frame.
            if sender.isUsingBadge && backgroundTask == .invalid {
                backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "End live mode") { [weak self] in
                    self?.endBackgroundTask()
                }
            }
            sender.stopLive()
            return
        }
        guard sender.isUsingBadge else {
            sender.stopForBackground()
            return
        }
        // iOS usually allows about 30 seconds, which is enough for a pattern.
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Send to badge") { [weak self] in
            self?.sender.stopForBackground()
            self?.endBackgroundTask()
        }
        if backgroundTask == .invalid {
            sender.stopForBackground()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        let task = backgroundTask
        backgroundTask = .invalid
        UIApplication.shared.endBackgroundTask(task)
    }
}
