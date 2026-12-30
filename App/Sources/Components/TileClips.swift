import Foundation
import Observation

/// The frames of one tile: a still picture that shows the design well, and the whole loop for playing it.
struct BrowserClip {
    let still: Frame
    let frames: [Frame]
    /// Seconds for one loop at the badge's own speed.
    let seconds: Double

    static let mostFrames = 80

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
        // A tile is small: a long animation is shown with fewer frames, spread over the same loop.
        var frames: [Frame] = FrameRenderer(design).film(count: BrowserClip.mostFrames)?.frames ?? []
        if frames.isEmpty { frames = [still] }
        let speed: Int = min(max(design.speed, 1), 8)
        let perSecond: Double = Badge.framesPerSecond[speed - 1]
        let played: Int = design.isText ? frames.count : max(design.isStill ? 1 : design.frameCount, 1)
        let seconds: Double = max(Double(played) / perSecond, 0.05)
        return BrowserClip(still: still, frames: frames, seconds: seconds)
    }
}

/// The pictures of the tiles in the preset browser, kept while the app runs. Used from the main thread only.
/// A tile is never empty: its still picture is made at once, the first time the tile is drawn (about a millisecond).
/// The moving frames are made in the background, a few tiles at a time, the tiles on screen first.
@Observable
final class BrowserClips {
    static let shared = BrowserClips()

    /// A tile that waits for its moving frames.
    private struct Job {
        let key: String
        let design: () -> Design
        /// The clock of the browser when a tile on screen last asked for it.
        var wanted: Double
        /// Counts up, so that tiles asked for at the same moment are made from the top down.
        let order: Int
    }

    private var clips: [String: BrowserClip] = [:]
    /// Not observed: they are filled in while tiles are drawn.
    @ObservationIgnored private var stills: [String: Frame] = [:]
    @ObservationIgnored private var waiting: [Job] = []
    @ObservationIgnored private var running: Set<String> = []
    @ObservationIgnored private var nextOrder: Int = 0
    @ObservationIgnored private let queue = DispatchQueue(label: "ledlab.browser", qos: .userInitiated, attributes: .concurrent)

    /// Text samples change the keys of the font tiles, so the stores are emptied when they have grown far past one full browser.
    private static let limit = 600
    /// Tiles made at the same time. The live preview and the interface keep the other cores.
    private static let workers: Int = ProcessInfo.processInfo.activeProcessorCount > 4 ? 3 : 2

    /// The still picture for a key. Made right here when it is not known yet.
    func still(for key: String, design: () -> Design) -> Frame {
        if let known = clips[key] { return known.still }
        if let known = stills[key] { return known }
        let frame: Frame = Thumbnails.picture(of: design())
        if stills.count >= BrowserClips.limit { stills.removeAll() }
        stills[key] = frame
        return frame
    }

    /// The moving frames for a key, or nil while they are being made. `time` is the browser's clock:
    /// the tiles that asked last are on screen and are made first.
    func clip(for key: String, at time: Double, design: @escaping () -> Design) -> BrowserClip? {
        if let known = clips[key] { return known }
        if running.contains(key) { return nil }
        if let index = waiting.firstIndex(where: { $0.key == key }) {
            waiting[index].wanted = time
        } else {
            waiting.append(Job(key: key, design: design, wanted: time, order: nextOrder))
            nextOrder += 1
        }
        startJobs()
        return nil
    }

    private func startJobs() {
        while running.count < BrowserClips.workers, !waiting.isEmpty {
            var best: Int = 0
            for index in 1..<max(waiting.count, 1) {
                let a: Job = waiting[index], b: Job = waiting[best]
                if a.wanted > b.wanted || (a.wanted == b.wanted && a.order < b.order) { best = index }
            }
            let job: Job = waiting.remove(at: best)
            running.insert(job.key)
            let key: String = job.key
            let design: () -> Design = job.design
            queue.async { [weak self] in
                let clip: BrowserClip = BrowserClip.make(design())
                DispatchQueue.main.async {
                    self?.store(clip, for: key)
                }
            }
        }
    }

    private func store(_ clip: BrowserClip, for key: String) {
        if clips.count >= BrowserClips.limit { clips.removeAll() }
        clips[key] = clip
        stills[key] = nil
        running.remove(key)
        startJobs()
    }
}
