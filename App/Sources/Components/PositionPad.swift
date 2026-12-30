import SwiftUI

/// One drag on the pad.
private struct PadDrag {
    let startX: Double
    let startY: Double
    var sentX: Double
    var sentY: Double
}

/// A piece of glass in the shape of the badge with a cross on it, which a finger moves both ways at once.
/// It moves by as much as the finger does, wherever the finger comes down.
struct PositionPad: View {
    let x: Double
    let y: Double
    /// How far it goes to either side, and up and down.
    let reachX: Double
    let reachY: Double
    let step: Double
    let onEditing: (Bool) -> Void
    /// Called with a place the pad can take. More of `y` is further down.
    let onChange: (Double, Double) -> Void

    @Environment(\.ledTint) private var tint
    @State private var drag: PadDrag?
    @GestureState private var isTouching = false

    private func snapped(_ raw: Double, reach: Double) -> Double {
        JS.fixed(min(max((raw / step).rounded() * step, -reach), reach), 4)
    }

    private var caption: String {
        "X \(ValueText.plain(x))  Y \(ValueText.plain(y))"
    }

    var body: some View {
        GeometryReader { proxy in
            ModeGlass {
                dots
                cross(in: proxy.size)
                GlassCaption(text: caption)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(8)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(moving(in: proxy.size))
        }
        .aspectRatio(CGFloat(2.6), contentMode: .fit)
        .onChange(of: isTouching) { _, touching in
            // Also reached when the system takes the touch away, which does not end the drag in the usual way.
            if !touching { finish() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Position"))
        .accessibilityValue(Text("x \(ValueText.plain(x)), y \(ValueText.plain(y))"))
        .accessibilityAction(named: Text("Move Left")) { move(byX: -step, y: 0) }
        .accessibilityAction(named: Text("Move Right")) { move(byX: step, y: 0) }
        .accessibilityAction(named: Text("Move Up")) { move(byX: 0, y: -step) }
        .accessibilityAction(named: Text("Move Down")) { move(byX: 0, y: step) }
    }

    private var dots: some View {
        Canvas { context, size in
            var path = Path()
            for column in 0..<Badge.width {
                for row in 0..<Badge.height {
                    let left: CGFloat = (CGFloat(column) + 0.5) / CGFloat(Badge.width) * size.width
                    let top: CGFloat = (CGFloat(row) + 0.5) / CGFloat(Badge.height) * size.height
                    path.addRect(CGRect(x: left - 0.75, y: top - 0.75, width: 1.5, height: 1.5))
                }
            }
            context.fill(path, with: .color(tint.color(0.35)))
        }
        .padding(8)
    }

    private func cross(in size: CGSize) -> some View {
        let centerX: CGFloat = size.width / 2 + CGFloat(x / reachX) * (size.width / 2 - 20)
        let centerY: CGFloat = size.height / 2 + CGFloat(y / reachY) * (size.height / 2 - 20)
        return ZStack {
            Rectangle()
                .fill(tint.on.opacity(0.4))
                .frame(width: size.width, height: 1)
                .position(x: size.width / 2, y: centerY)
            Rectangle()
                .fill(tint.on.opacity(0.4))
                .frame(width: 1, height: size.height)
                .position(x: centerX, y: size.height / 2)
            Circle()
                .strokeBorder(Panel.lit(tint), lineWidth: 2.5)
                .background(Circle().fill(tint.on.opacity(drag == nil ? 0.25 : 0.6)))
                .frame(width: 26, height: 26)
                .shadow(color: tint.on.opacity(0.7), radius: 5)
                .position(x: centerX, y: centerY)
        }
        .allowsHitTesting(false)
    }

    private func moving(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in
                touching = true
            }
            .onChanged { event in
                changed(event.translation, in: size)
            }
            .onEnded { _ in
                finish()
            }
    }

    private func changed(_ translation: CGSize, in size: CGSize) {
        var d: PadDrag
        if let current = drag {
            d = current
        } else {
            d = PadDrag(startX: x, startY: y, sentX: x, sentY: y)
            onEditing(true)
        }
        let roomX: Double = max(Double(size.width) / 2 - 20, 1)
        let roomY: Double = max(Double(size.height) / 2 - 20, 1)
        let nextX: Double = snapped(d.startX + Double(translation.width) / roomX * reachX, reach: reachX)
        let nextY: Double = snapped(d.startY + Double(translation.height) / roomY * reachY, reach: reachY)
        let isNew: Bool = nextX != d.sentX || nextY != d.sentY
        d.sentX = nextX
        d.sentY = nextY
        drag = d
        if isNew { onChange(nextX, nextY) }
    }

    private func finish() {
        guard drag != nil else { return }
        drag = nil
        onEditing(false)
    }

    private func move(byX dx: Double, y dy: Double) {
        onChange(snapped(x + dx, reach: reachX), snapped(y + dy, reach: reachY))
    }
}
