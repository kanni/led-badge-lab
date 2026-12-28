import Foundation
import Observation

/// Small still pictures of designs for the preset rows and grids, made in the background and kept.
@Observable
final class Thumbnails {
    private var frames: [String: Frame] = [:]
    @ObservationIgnored private var pending: Set<String> = []
    @ObservationIgnored private let queue = DispatchQueue(label: "ledlab.thumbnails", qos: .utility)

    /// The picture for a key, or nil while it is being made. `design` is only called off the main thread.
    func frame(for key: String, design: @escaping () -> Design) -> Frame? {
        if let known = frames[key] { return known }
        if !pending.contains(key) {
            pending.insert(key)
            queue.async { [weak self] in
                let frame = Thumbnails.picture(of: design())
                DispatchQueue.main.async {
                    self?.frames[key] = frame
                    self?.pending.remove(key)
                }
            }
        }
        return nil
    }

    func forget(_ key: String) {
        frames[key] = nil
    }

    /// A moment that shows the design well.
    static func picture(of design: Design) -> Frame {
        // Scrolling text starts out of sight. This is when it has just come in.
        if design.isText, let strip = TextPlan.of(design.x).strip {
            let left = max(0, (Badge.width - strip.count) / 2)
            return TextPlan.of(design.x).frames[Badge.width - left]
        }
        if design.isText && design.x.move == .type { return TextPlan.of(design.x).frames.last ?? [] }
        let t: Double = design.isStill ? design.moment : (design.isSolid ? 0.35 : 0.1)
        return FrameRenderer(design).frame(at: t)
    }

    /// The start of a text in one font, on one line.
    static func fontDesign(_ font: PixelFont, text: String) -> Design {
        var design = Design()
        design.kind = .text
        design.x.text = text
        design.x.font = font.key
        design.x.move = .still
        return design
    }

    /// A shape on its own, turned a little so that it reads as a solid.
    static func shapeDesign(_ solid: Solid) -> Design {
        var o = SolidSettings.design(solid.key, "still")
        o.ry = 25
        o.size = SolidRender.fit(o)
        if solid.isFlat || solid.isLong { o.ry = 0 }
        var design = Design()
        design.kind = .solid
        design.o = o
        return design
    }
}
