import Foundation
import Observation

/// Remembers whether a flash got past its first step. The engine reports progress on any thread,
/// and the answer is needed the moment the flash ends, so it is kept behind a lock.
private final class StepMark: @unchecked Sendable {
    private let lock = NSLock()
    private var passed = false

    func note(_ step: FlashStep) {
        guard step != .starting else { return }
        lock.lock()
        passed = true
        lock.unlock()
    }

    var hasPassedStart: Bool {
        lock.lock()
        defer { lock.unlock() }
        return passed
    }
}

/// The state of the one thing this app does: put a firmware file on the badge.
///
/// The badge stays in flashing mode for about ten seconds only. So the user arms the app first,
/// and the flash starts by itself the moment the badge shows up.
@Observable
@MainActor
final class FlashModel {
    enum Phase: Equatable {
        case idle
        case waiting
        case flashing(FlashProgress)
        case done
        case failed(String)
    }

    /// The phase without its details, for animations and for anything that only asks "which one".
    enum PhaseKind: Equatable {
        case idle, waiting, flashing, done, failed
    }

    /// The chosen firmware.
    private(set) var file: FirmwareFile?
    /// Why the last chosen or dropped file was refused.
    private(set) var fileError: String?
    private(set) var phase = Phase.idle
    /// What the watcher last saw on USB.
    private(set) var connection = BadgeConnection.none
    /// True while the file chooser is open.
    var isChoosingFile = false

    @ObservationIgnored private let flasher: any Flasher
    @ObservationIgnored private let load: (URL) throws -> FirmwareFile
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Counts the flashes, so that progress from an earlier one is not shown.
    @ObservationIgnored private var run = 0
    @ObservationIgnored private var hasRetried = false
    /// Keeps the Mac awake while the badge is being written.
    @ObservationIgnored private var activity: NSObjectProtocol?

    init(flasher: any Flasher, load: @escaping (URL) throws -> FirmwareFile = { try FirmwareFile.load($0) }) {
        self.flasher = flasher
        self.load = load
    }

    // MARK: Questions

    var phaseKind: PhaseKind {
        switch phase {
        case .idle: return .idle
        case .waiting: return .waiting
        case .flashing: return .flashing
        case .done: return .done
        case .failed: return .failed
        }
    }

    var isFlashing: Bool { phaseKind == .flashing }

    /// True while a new file must not be chosen.
    var isBusy: Bool { phaseKind == .waiting || phaseKind == .flashing }

    /// True while the badge is being written. An interrupted flash leaves the badge without firmware,
    /// so the app must not quit and the window must not close.
    var blocksQuit: Bool { isFlashing && task != nil }

    var buttonTitle: String {
        switch phase {
        case .done: return "Flash Again"
        case .failed: return "Try Again"
        default: return "Flash Badge"
        }
    }

    /// One sentence about what is happening. Shown above the button, and read by VoiceOver for the badge.
    var statusText: String {
        switch phase {
        case .idle:
            return file == nil ? "Choose a firmware file first."
                               : "Flashing replaces the firmware on the badge. Stored messages stay."
        case .waiting:
            return "Waiting for the badge. Hold KEY2 for 3 seconds."
        case .flashing(let progress):
            return Self.text(for: progress.step) + " Do not unplug the badge."
        case .done:
            return "The badge has the new firmware."
        case .failed(let message):
            return message
        }
    }

    static func text(for step: FlashStep) -> String {
        switch step {
        case .starting: return "Starting…"
        case .erasing: return "Erasing…"
        case .writing: return "Writing…"
        case .verifying: return "Verifying…"
        case .restarting: return "Restarting the badge…"
        }
    }

    // MARK: Actions

    /// Takes a firmware file. Ignored while waiting or flashing.
    func choose(_ url: URL) {
        guard !isBusy else { return }
        do {
            file = try load(url)
            fileError = nil
        } catch {
            // The earlier file goes too, so that the button cannot flash a file the user did not mean.
            file = nil
            fileError = error.localizedDescription
        }
        phase = .idle
    }

    /// Opens the file chooser. Ignored while waiting or flashing.
    func showChooser() {
        guard !isBusy else { return }
        isChoosingFile = true
    }

    /// The main button. Starts at once when the badge is in flashing mode, and waits for it otherwise.
    func flashTapped() {
        guard file != nil, !isBusy else { return }
        hasRetried = false
        if connection == .flashingMode {
            start()
        } else {
            phase = .waiting
        }
    }

    func cancelWaiting() {
        guard phase == .waiting else { return }
        phase = .idle
    }

    /// The watcher saw the badge come, go or change mode.
    func connectionChanged(_ new: BadgeConnection) {
        connection = new
        if phase == .waiting && new == .flashingMode {
            start()
        }
    }

    /// Returns when no flash is running. For tests.
    func settle() async {
        while let current = task {
            await current.value
        }
    }

    // MARK: Flashing

    private func start() {
        guard let file = file, task == nil else { return }
        run += 1
        let current = run
        let mark = StepMark()
        let flasher = self.flasher
        let url = file.url
        // Progress can arrive on any thread. This brings it to the main actor.
        let show: @MainActor @Sendable (FlashProgress) -> Void = { [weak self] progress in
            self?.report(progress, run: current)
        }
        phase = .flashing(FlashProgress(step: .starting, fraction: nil))
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled],
                                                             reason: "Flashing the badge")
        }
        task = Task { [weak self] in
            do {
                try await flasher.flash(url) { progress in
                    mark.note(progress.step)
                    Task { @MainActor in show(progress) }
                }
                self?.finish(nil, hasPassedStart: true)
            } catch {
                self?.finish(error, hasPassedStart: mark.hasPassedStart)
            }
        }
    }

    private func report(_ progress: FlashProgress, run: Int) {
        guard run == self.run, task != nil, isFlashing else { return }
        phase = .flashing(progress)
    }

    private func finish(_ error: Error?, hasPassedStart: Bool) {
        task = nil
        guard let error = error else {
            endActivity()
            phase = .done
            return
        }
        // The badge is in flashing mode for a short time only, and the user may still be holding the key.
        // Nothing was written yet, so wait for the badge once more without a word.
        if let known = error as? FlashError, known == .badgeNotFound, !hasPassedStart, !hasRetried {
            hasRetried = true
            if connection == .flashingMode {
                start()
            } else {
                endActivity()
                phase = .waiting
            }
            return
        }
        endActivity()
        phase = .failed(error.localizedDescription)
    }

    private func endActivity() {
        if let activity = activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
        activity = nil
    }
}

// MARK: Demo

extension FlashModel {
    /// The states the window can be put into for screenshots, with `--demo-state=`.
    enum DemoState: String {
        case idle, file, waiting, flashing, done, failed
    }

    /// A firmware file that does not exist on disk.
    static let sampleFile = FirmwareFile(url: URL(fileURLWithPath: "/tmp/led-badge-lean-usb-c.bin"),
                                         name: "led-badge-lean-usb-c.bin",
                                         size: 58_412,
                                         sha256: "9f2c4a7be1d05386a4c7e19b30d2f8a65b1e7c904d3a6f28e5b0c7d1a2f493e6",
                                         board: .usbC)

    /// A model that shows one state and stays there.
    static func demo(_ state: DemoState) -> FlashModel {
        let model = FlashModel(flasher: PreviewFlasher())
        model.connection = .running(version: "3f9c2ab.")
        if state != .idle { model.file = sampleFile }
        switch state {
        case .idle, .file:
            break
        case .waiting:
            model.phase = .waiting
        case .flashing:
            model.connection = .flashingMode
            model.phase = .flashing(FlashProgress(step: .writing, fraction: 0.55))
        case .done:
            model.connection = .running(version: "8d41e07.")
            model.phase = .done
        case .failed:
            model.connection = .none
            model.phase = .failed("The badge did not answer. Hold KEY2 for 3 seconds and try again.")
        }
        return model
    }

    /// A model that flashes nothing but behaves as if it did, with the sample file already chosen.
    static func liveDemo() -> FlashModel {
        let model = FlashModel(flasher: PreviewFlasher())
        model.connection = .running(version: "3f9c2ab.")
        model.file = sampleFile
        return model
    }
}
