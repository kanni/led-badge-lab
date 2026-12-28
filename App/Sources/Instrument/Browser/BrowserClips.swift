import Foundation
import Observation

/// The frames of one tile: a still picture that shows the design well, and the whole loop for playing it.
struct BrowserClip {
    let still: Frame
    let frames: [Frame]
    /// Seconds for one loop at the badge's own speed.
    let seconds: Double

    /// The frame at a time in seconds. The still picture when the tile does not move.
    func frame(at time: Double, moves: Bool) -> Frame {
        let count: Int = frames.count
        guard moves, count > 1, seconds > 0 else { return still }
        var rest: Double = time.truncatingRemainder(dividingBy: seconds)
        if rest < 0 { rest += seconds }
        let index: Int = Int((rest / seconds * Double(count)).rounded(.down))
        return frames[min(max(index, 0), count - 1)]
    }

    /// Call away from the main thread.
    static func make(_ design: Design) -> BrowserClip {
        let still: Frame = Thumbnails.picture(of: design)
        var frames: [Frame] = Frames.of(design)
        if frames.isEmpty { frames = [still] }
        let speed: Int = min(max(design.speed, 1), 8)
        let perSecond: Double = Badge.framesPerSecond[speed - 1]
        let seconds: Double = max(Double(frames.count) / perSecond, 0.05)
        return BrowserClip(still: still, frames: frames, seconds: seconds)
    }
}

/// The frames of the tiles in the preset browser, made once in the background and kept while the app runs.
/// Used from the main thread only; the rendering itself runs on its own queue, one tile after the other.
@Observable
final class BrowserClips {
    static let shared = BrowserClips()

    private var clips: [String: BrowserClip] = [:]
    @ObservationIgnored private var pending: Set<String> = []
    @ObservationIgnored private let queue = DispatchQueue(label: "ledlab.browser", qos: .utility)

    /// Text samples change the keys of the font tiles, so the store is emptied when it has grown far past one full browser.
    private static let limit = 600

    /// The frames for a key, or nil while they are being made. `design` is only called off the main thread.
    func clip(for key: String, design: @escaping () -> Design) -> BrowserClip? {
        if let known = clips[key] { return known }
        if !pending.contains(key) {
            pending.insert(key)
            queue.async { [weak self] in
                let clip: BrowserClip = BrowserClip.make(design())
                DispatchQueue.main.async {
                    self?.store(clip, for: key)
                }
            }
        }
        return nil
    }

    private func store(_ clip: BrowserClip, for key: String) {
        if clips.count >= BrowserClips.limit { clips.removeAll() }
        clips[key] = clip
        pending.remove(key)
    }
}
