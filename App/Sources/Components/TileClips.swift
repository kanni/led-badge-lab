import Foundation
import Observation

/// The frames of one tile: a still picture that shows the design well, and the whole loop for playing it.
struct TileClip {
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
    static func make(_ art: Composition) -> TileClip {
        let still: Frame = Thumbnails.picture(of: art)
        // A tile is small: a long animation is shown with fewer frames, spread over the same loop.
        var frames: [Frame] = CompositionRenderer(art).film(count: TileClip.mostFrames)?.frames ?? []
        if frames.isEmpty { frames = [still] }
        let speed: Int = min(max(art.speed, 1), 8)
        let perSecond: Double = Badge.framesPerSecond[speed - 1]
        // A text alone plays the frames that were made, at the badge's pace.
        let isText: Bool = art.only?.isText ?? false
        let played: Int = isText ? frames.count : max(art.isStill ? 1 : art.frameCount, 1)
        let seconds: Double = max(Double(played) / perSecond, 0.05)
        return TileClip(still: still, frames: frames, seconds: seconds)
    }
}

/// The pictures of the tiles of every grid, kept while the app runs. Used from the main thread only.
/// A tile is never empty: its still picture is made at once, the first time the tile is drawn (about a millisecond).
/// The moving frames are made in the background, a few tiles at a time, the tiles on screen first.
@Observable
final class TileClips {
    static let shared = TileClips()

    /// A tile that waits for its moving frames.
    private struct Job {
        let key: String
        let art: () -> Composition
        /// The clock of the grid when a tile on screen last asked for it.
        var wanted: Double
        /// Counts up, so that tiles asked for at the same moment are made from the top down.
        let order: Int
    }

    private var clips: [String: TileClip] = [:]
    /// Not observed: they are filled in while tiles are drawn.
    @ObservationIgnored private var stills: [String: Frame] = [:]
    @ObservationIgnored private var waiting: [Job] = []
    @ObservationIgnored private var running: Set<String> = []
    @ObservationIgnored private var nextOrder: Int = 0
    @ObservationIgnored private let queue = DispatchQueue(label: "ledlab.browser", qos: .userInitiated, attributes: .concurrent)

    /// Text samples change the keys of the font tiles, so the stores are emptied when they have grown far past one full grid.
    private static let limit = 600
    /// Tiles made at the same time. The live preview and the interface keep the other cores.
    private static let workers: Int = ProcessInfo.processInfo.activeProcessorCount > 4 ? 3 : 2

    /// The still picture for a key. Made right here when it is not known yet.
    func still(for key: String, art: () -> Composition) -> Frame {
        if let known = clips[key] { return known.still }
        if let known = stills[key] { return known }
        let frame: Frame = Thumbnails.picture(of: art())
        if stills.count >= TileClips.limit { stills.removeAll() }
        stills[key] = frame
        return frame
    }

    /// The moving frames for a key, or nil while they are being made. `time` is the grid's clock:
    /// the tiles that asked last are on screen and are made first.
    func clip(for key: String, at time: Double, art: @escaping () -> Composition) -> TileClip? {
        if let known = clips[key] { return known }
        if running.contains(key) { return nil }
        if let index = waiting.firstIndex(where: { $0.key == key }) {
            waiting[index].wanted = time
        } else {
            waiting.append(Job(key: key, art: art, wanted: time, order: nextOrder))
            nextOrder += 1
        }
        startJobs()
        return nil
    }

    private func startJobs() {
        while running.count < TileClips.workers, !waiting.isEmpty {
            var best: Int = 0
            for index in 1..<max(waiting.count, 1) {
                let a: Job = waiting[index], b: Job = waiting[best]
                if a.wanted > b.wanted || (a.wanted == b.wanted && a.order < b.order) { best = index }
            }
            let job: Job = waiting.remove(at: best)
            running.insert(job.key)
            let key: String = job.key
            let art: () -> Composition = job.art
            queue.async { [weak self] in
                let clip: TileClip = TileClip.make(art())
                DispatchQueue.main.async {
                    self?.store(clip, for: key)
                }
            }
        }
    }

    private func store(_ clip: TileClip, for key: String) {
        if clips.count >= TileClips.limit { clips.removeAll() }
        clips[key] = clip
        stills[key] = nil
        running.remove(key)
        startJobs()
    }
}
