import Foundation

/// What the flash is doing, in the order it happens.
enum FlashStep: Int, Equatable, Sendable {
    case starting, erasing, writing, verifying, restarting
}

struct FlashProgress: Equatable, Sendable {
    let step: FlashStep
    /// 0...1 over the whole flash if known, nil if not. Never goes back.
    let fraction: Double?
}

enum FlashError: LocalizedError, Equatable {
    /// No wchisp in the app or on the Mac.
    case toolMissing
    /// The badge is not in flashing mode (any more).
    case badgeNotFound
    /// The badge vanished during the flash.
    case badgeLost
    case verifyFailed
    /// Anything else: what the tool said last.
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .toolMissing:
            return "The flashing tool wchisp is missing. Download the app again, or install wchisp with “cargo install wchisp”."
        case .badgeNotFound:
            return "The badge is not in flashing mode. Hold KEY2, the key next to the USB port, for 3 seconds, then flash within 10 seconds."
        case .badgeLost:
            return "The badge went away during the flash. Check the cable, hold KEY2 for 3 seconds and flash again."
        case .verifyFailed:
            return "The badge does not hold what was written. Hold KEY2, the key next to the USB port, for 3 seconds and flash again."
        case .failed(let message):
            let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return "The flash failed. Put the badge in flashing mode and try again." }
            return "The flash failed: \(text) Put the badge in flashing mode and try again."
        }
    }
}

/// Writes a firmware file to a badge that is in flashing mode.
protocol Flasher: Sendable {
    /// Returns when the badge has been written, verified and restarted.
    /// The progress callback may be called from any thread.
    func flash(_ file: URL, progress: @escaping @Sendable (FlashProgress) -> Void) async throws
}

/// Flashes nothing, takes 4 seconds and succeeds. For previews and for the demo mode.
struct PreviewFlasher: Flasher {
    init() {}

    func flash(_ file: URL, progress: @escaping @Sendable (FlashProgress) -> Void) async throws {
        let ticks = 40
        progress(FlashProgress(step: .starting, fraction: 0))
        for tick in 1...ticks {
            try? await Task.sleep(nanoseconds: 100_000_000)
            let fraction = Double(tick) / Double(ticks)
            let step: FlashStep
            if fraction < FlashFractions.writeStart {
                step = .erasing
            } else if fraction < FlashFractions.verifyStart {
                step = .writing
            } else if fraction < FlashFractions.restart {
                step = .verifying
            } else {
                step = .restarting
            }
            progress(FlashProgress(step: step, fraction: fraction))
        }
    }
}

/// Where each step lies in the whole flash. Writing takes by far the longest on the badge.
enum FlashFractions {
    static let eraseStart = 0.02
    static let writeStart = 0.08
    static let verifyStart = 0.70
    static let verifyEnd = 0.97
    static let restart = 0.98
}
