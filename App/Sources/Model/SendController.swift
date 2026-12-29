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
        /// Connected, and showing frames as they come.
        case live
        case done
        case failed
    }

    private(set) var phase = Phase.idle
    private(set) var message = ""
    /// 0 to 1 once packets are on their way, nil before that.
    private(set) var progress: Double?
    private(set) var canOpenSettings = false
    /// Counts up so that the screen can give a haptic tap for each outcome.
    private(set) var successes = 0
    private(set) var failures = 0

    /// What the badge of the last connection can do. Nil for the original firmware, and before any connection.
    private(set) var abilities: BadgeAbilities?
    /// Live frames that reached the badge in the last second.
    private(set) var liveRate = 0

    let sender = BadgeSender()
    @ObservationIgnored var onSuccess: (() -> Void)?
    /// Called once for each connection with whether the badge runs the lean firmware.
    @ObservationIgnored var onFirmware: ((Firmware) -> Void)?
    /// Called with the code of a failure, after the message is set.
    @ObservationIgnored var onFailure: ((String) -> Void)?
    @ObservationIgnored private var rateTimer: Timer?
    @ObservationIgnored private var countedFrames = 0
    @ObservationIgnored private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    @ObservationIgnored private var observer: NSObjectProtocol?

    var isSending: Bool { phase == .working }
    var isLive: Bool { phase == .live }
    /// True from the start of a live connection until it has ended.
    private(set) var wantsLive = false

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

    /// `legacy` must come from `Export.encode`, which enforces the size limit, and `container` from
    /// `Export.container`. Both are checked once more here. The badge gets the one its firmware takes.
    func send(legacy: [UInt8]?, container: [UInt8]? = nil, careful: Bool) {
        guard !sender.isBusy else { return }
        var problem: String? = legacy == nil && container == nil ? "The badge data is not valid, so nothing was sent." : nil
        if let legacy = legacy { problem = problem ?? BadgePacket.problem(with: legacy) }
        if let container = container { problem = problem ?? LeanBadge.problem(with: container, room: .max) }
        if let problem = problem {
            fail(problem)
            return
        }
        begin()
        _ = sender.start(.upload(legacy: legacy, container: container), careful: careful)
    }

    /// Connects and stays connected, to show frames on the badge as they are made.
    func startLive() {
        guard !sender.isBusy else { return }
        begin()
        wantsLive = true
        _ = sender.start(.live)
    }

    func stopLive() {
        guard wantsLive else { return }
        sender.cancel()
    }

    /// Shows one frame on the badge. Does nothing unless live mode is on.
    func showLive(_ shades: Shades) {
        guard phase == .live else { return }
        sender.showLive(shades)
    }

    private func begin() {
        phase = .working
        message = "Looking for your badge."
        progress = nil
        canOpenSettings = false
        UIApplication.shared.isIdleTimerDisabled = true // Keep the screen on while sending.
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
        case .abilities(let found):
            abilities = found
            onFirmware?(found == nil ? .original : .lean)
        case .live:
            phase = .live
            message = "Live"
            progress = nil
            successes += 1
            startRate()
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
            onFailure?(code)
        }
    }

    private func ended() {
        UIApplication.shared.isIdleTimerDisabled = false
        endBackgroundTask()
        wantsLive = false
        rateTimer?.invalidate()
        rateTimer = nil
        liveRate = 0
    }

    /// Counts once a second how many frames went out, for the status line.
    private func startRate() {
        countedFrames = sender.liveFrameCount
        rateTimer?.invalidate()
        rateTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self, self.phase == .live else { return }
            let count: Int = self.sender.liveFrameCount
            let rate: Int = max(count - self.countedFrames, 0)
            self.countedFrames = count
            if rate != self.liveRate { self.liveRate = rate }
        }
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
        // Live has nothing to finish: without the app in front there are no frames to show.
        guard sender.isUsingBadge, !wantsLive else {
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
