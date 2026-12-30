import Foundation

/// The frames of a composition together with what the info line says about them.
struct RenderResult {
    let art: Composition
    let frames: [Frame]
    /// The levels of brightness of each frame, for a composition that has them on the badge in use.
    let shades: [Shades]?
    let info: PreviewInfo
    /// The share of lit LEDs of the layer being edited on its own, in percent: what its Amount knob sets.
    let layerPercent: Int
    /// The firmware the frames were made for. It decides how many there are and whether they have levels.
    let firmware: Firmware
    /// True for a first look at a long animation: fewer frames, spread over the whole loop.
    var isDraft = false

    /// Long animations take a moment, so the preview gets this many frames first.
    static let draftFrames = 40

    /// Whether a first look with fewer frames is worth making. A text alone is set at once.
    static func isLong(_ art: Composition) -> Bool {
        let shown: [Design] = art.visible
        if shown.count == 1 && shown[0].isText { return false }
        return !art.isStill && art.frameCount > 2 * draftFrames
    }

    static func make(_ art: Composition, selected: Int = 0, draft: Bool = false, isCancelled: () -> Bool = { false }) -> RenderResult? {
        let firmware = Badge.firmware
        let renderer = CompositionRenderer(art)
        guard let film = renderer.film(count: draft ? draftFrames : nil, isCancelled: isCancelled) else { return nil }
        // Only a pattern alone can jump where its loop repeats.
        let shown: [Design] = art.visible
        let isPattern: Bool = shown.count == 1 && shown[0].kind == .pattern
        let loopEnd: Frame? = art.isStill || !isPattern ? nil : renderer.frame(at: 1)
        let info: PreviewInfo = PreviewInfo.make(for: art, frames: film.frames, loopEnd: loopEnd)
        var layerPercent: Int = info.litPercent
        if shown.count > 1, art.layers.indices.contains(selected), art[selected].kind == .pattern {
            // A few frames are enough to tell how full one layer is.
            let alone: [Frame] = FrameRenderer(art[selected]).film(count: 12, isCancelled: isCancelled)?.frames ?? []
            layerPercent = Int(JS.round(Frames.share(alone) * 100))
        }
        return RenderResult(art: art, frames: film.frames, shades: film.shades,
                            info: info, layerPercent: layerPercent,
                            firmware: firmware, isDraft: draft)
    }
}

/// Computes frames away from the main thread. A newer request cancels an older one,
/// so dragging a slider never waits for frames that are no longer wanted.
final class FrameWorker {
    private let queue = DispatchQueue(label: "ledlab.frames", qos: .userInitiated)
    private let lock = NSLock()
    private var latest = 0

    private func isLatest(_ ticket: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return ticket == latest
    }

    /// Call on the main thread. `done` runs on the main thread, and only for the newest request.
    /// For a long animation it runs twice: with a draft, then with all frames.
    func render(_ art: Composition, selected: Int, done: @escaping (RenderResult) -> Void) {
        lock.lock()
        latest += 1
        let ticket = latest
        lock.unlock()
        queue.async { [weak self] in
            guard let self = self, self.isLatest(ticket) else { return }
            if RenderResult.isLong(art) {
                guard let draft = RenderResult.make(art, selected: selected, draft: true, isCancelled: { !self.isLatest(ticket) }) else { return }
                DispatchQueue.main.async {
                    if self.isLatest(ticket) { done(draft) }
                }
            }
            guard let result = RenderResult.make(art, selected: selected, isCancelled: { !self.isLatest(ticket) }) else { return }
            DispatchQueue.main.async {
                if self.isLatest(ticket) { done(result) }
            }
        }
    }
}
