import Foundation

/// The frames of a design together with what the info line says about them.
struct RenderResult {
    let design: Design
    let frames: [Frame]
    /// The levels of brightness of each frame, for a design that has them on the badge in use.
    let shades: [Shades]?
    let info: PreviewInfo
    /// The firmware the frames were made for. It decides how many there are and whether they have levels.
    let firmware: Firmware
    /// True for a first look at a long animation: fewer frames, spread over the whole loop.
    var isDraft = false

    /// Long animations take a moment, so the preview gets this many frames first.
    static let draftFrames = 40

    static func make(_ design: Design, draft: Bool = false, isCancelled: () -> Bool = { false }) -> RenderResult? {
        let firmware = Badge.firmware
        let renderer = FrameRenderer(design)
        guard let film = renderer.film(count: draft ? draftFrames : nil, isCancelled: isCancelled) else { return nil }
        let loopEnd = design.isStill || design.kind != .pattern ? nil : renderer.frame(at: 1)
        return RenderResult(design: design, frames: film.frames, shades: film.shades,
                            info: PreviewInfo.make(for: design, frames: film.frames, loopEnd: loopEnd),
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
    func render(_ design: Design, done: @escaping (RenderResult) -> Void) {
        lock.lock()
        latest += 1
        let ticket = latest
        lock.unlock()
        queue.async { [weak self] in
            guard let self = self, self.isLatest(ticket) else { return }
            if !design.isText && !design.isStill && design.frameCount > 2 * RenderResult.draftFrames {
                guard let draft = RenderResult.make(design, draft: true, isCancelled: { !self.isLatest(ticket) }) else { return }
                DispatchQueue.main.async {
                    if self.isLatest(ticket) { done(draft) }
                }
            }
            guard let result = RenderResult.make(design, isCancelled: { !self.isLatest(ticket) }) else { return }
            DispatchQueue.main.async {
                if self.isLatest(ticket) { done(result) }
            }
        }
    }
}
