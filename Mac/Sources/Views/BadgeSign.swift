import SwiftUI

/// The badge at the top of the window. It shows in LEDs what the app is doing.
@MainActor
struct BadgeSign: View {
    let model: FlashModel
    /// True while a file is dragged over the window.
    var isDropTarget = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ledTint) private var tint
    /// When the current movement began.
    @State private var start = Date()

    /// What `LEDMatrix` puts around the LEDs on every side: its black margin and its frame.
    private static let edge: CGFloat = 10

    /// The height of the whole badge, frame included, when it is this wide.
    static func height(forWidth width: CGFloat) -> CGFloat {
        (width - 2 * edge) * CGFloat(Badge.height) / CGFloat(Badge.width) + 2 * edge
    }

    var body: some View {
        let content: PixelSign.Content = PixelSign.content(phase: model.phase, hasFile: model.file != nil, reduceMotion: reduceMotion)
        let moves: Bool = content.moves && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / PixelSign.ticksPerSecond, paused: !moves)) { timeline in
            LEDMatrix(frame: PixelSign.frame(content, tick: moves ? tick(at: timeline.date) : PixelSign.middleTick))
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Panel.lit(tint), lineWidth: 2)
            }
        }
        .onChange(of: content.restartKey) { _, _ in
            start = Date()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Badge")
        .accessibilityValue(model.statusText)
        .accessibilityAddTraits(.isImage)
    }

    private func tick(at date: Date) -> Int {
        max(0, Int(date.timeIntervalSince(start) * PixelSign.ticksPerSecond))
    }
}
