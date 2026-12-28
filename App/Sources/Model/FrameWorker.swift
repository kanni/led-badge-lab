import Foundation

/// The frames of a design together with what the info line says about them.
struct RenderResult {
    let design: Design
    let frames: [Frame]
    let info: PreviewInfo

    static func make(_ design: Design, isCancelled: () -> Bool = { false }) -> RenderResult? {
        let renderer = FrameRenderer(design)
        guard let frames = renderer.frames(isCancelled: isCancelled) else { return nil }
        let loopEnd = design.isStill || design.kind != .pattern ? nil : renderer.frame(at: 1)
        return RenderResult(design: design, frames: frames,
                            info: PreviewInfo.make(for: design, frames: frames, loopEnd: loopEnd))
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
    func render(_ design: Design, done: @escaping (RenderResult) -> Void) {
        lock.lock()
        latest += 1
        let ticket = latest
        lock.unlock()
        queue.async { [weak self] in
            guard let self = self, self.isLatest(ticket) else { return }
            guard let result = RenderResult.make(design, isCancelled: { !self.isLatest(ticket) }) else { return }
            DispatchQueue.main.async {
                if self.isLatest(ticket) { done(result) }
            }
        }
    }
}
