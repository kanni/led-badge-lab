import Foundation

/// Still pictures of designs for the tiles, and the designs the tiles of shapes and fonts show.
enum Thumbnails {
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

    /// A moment that shows a composition well: the one of its layer when it has one, else a moment of the whole loop.
    static func picture(of art: Composition) -> Frame {
        let shown: [Design] = art.visible
        if shown.count == 1 { return picture(of: shown[0]) }
        return CompositionRenderer(art).frame(at: art.isStill ? 0 : 0.35)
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
