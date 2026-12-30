import SwiftUI
import UIKit

/// One knob as it stands now: what it is called, what it shows and the range it turns through.
struct KnobReading {
    var title = ""
    /// The value as the panel letters it.
    var text = ""
    /// The value as VoiceOver says it.
    var spoken = ""
    var value = 0.0
    var low = 0.0
    var high = 1.0
    var step = 1.0
    /// Where a double tap puts it. Nil when the control has no natural start.
    var reset: Double?
    /// Whether each step is felt as a tick.
    var clicks = false
    /// Marks around the knob. 0 for none.
    var tickCount = 0
    var showsArc = true
    /// The key that joins the changes of one drag into one step for Undo.
    var editKey = ""
    var editName = "Change"

    var fraction: Double {
        guard high > low else { return 0 }
        return min(max((value - low) / (high - low), 0), 1)
    }

    /// The nearest value the control can take.
    func snapped(_ raw: Double) -> Double {
        let stepped: Double = low + ((raw - low) / step).rounded() * step
        return JS.fixed(min(max(stepped, low), high), 4)
    }

    /// How far one swipe of VoiceOver moves it.
    var nudge: Double {
        let steps: Double = (high - low) / step
        if steps <= 24 { return step }
        return max(step, ((high - low) / 20 / step).rounded() * step)
    }
}

/// The taps a knob gives to the finger. The generators are made when a knob is first touched.
final class KnobHaptics {
    private var selection: UISelectionFeedbackGenerator?
    private var impact: UIImpactFeedbackGenerator?

    func prepare() {
        if selection == nil { selection = UISelectionFeedbackGenerator() }
        if impact == nil { impact = UIImpactFeedbackGenerator(style: .rigid) }
        selection?.prepare()
        impact?.prepare()
    }

    /// One step of a stepped knob.
    func tick() {
        selection?.selectionChanged()
        selection?.prepare()
    }

    /// The knob reached the end of its range.
    func end() {
        impact?.impactOccurred()
        impact?.prepare()
    }
}

/// One drag on a knob, from the finger coming down to its leaving.
private struct KnobDrag {
    /// 0 until the first 5 points have decided it, then 1 for sideways and 2 for up and down.
    var axis = 0
    /// How far along the axis the finger was at the last event.
    var lastAlong = 0.0
    /// The value the finger has turned to, before it is snapped to a step.
    var raw: Double
    /// The last value that was given on.
    var sent: Double
    var atEnd = false
    var moved = false
}

/// A knob with its name and value below it.
/// Drag up or to the right for more; moving the finger away across that direction makes it finer.
/// A double tap puts it back to its start. Custom, because no system control turns.
struct Knob: View {
    let reading: KnobReading
    /// The width and height of the dial.
    var size: CGFloat = 52
    /// A finger came down (true) or left (false).
    let onTouch: (Bool) -> Void
    /// Called with a value the control can take.
    let onChange: (Double) -> Void

    @Environment(\.ledTint) private var tint
    @State private var drag: KnobDrag?
    @State private var lastTap = Date.distantPast
    @State private var haptics = KnobHaptics()
    @GestureState private var isTouching = false

    /// Points of travel for the whole range.
    private static let travel = 200.0

    var body: some View {
        VStack(spacing: 3) {
            KnobDial(fraction: reading.fraction, tickCount: reading.tickCount, showsArc: reading.showsArc,
                     size: size, isTurning: drag != nil)
            Text(reading.title)
                .font(Panel.text(9.5))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
            Text(reading.text)
                .font(Panel.mono(10.5))
                .foregroundStyle(Panel.lit(tint))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .gesture(turning)
        .onChange(of: isTouching) { _, touching in
            // Also reached when the system takes the touch away, which does not end the drag in the usual way.
            if !touching { finish() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(reading.title.capitalized))
        .accessibilityValue(Text(reading.spoken))
        .accessibilityAdjustableAction { direction in
            adjust(direction)
        }
        .accessibilityShowsLargeContentViewer {
            Text(reading.title + " " + reading.text)
        }
    }

    private var turning: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in
                touching = true
            }
            .onChanged { value in
                changed(value.translation)
            }
            .onEnded { _ in
                finish()
            }
    }

    /// Full rate near the axis, falling smoothly to about a seventh once the finger is more than 60 points away from it.
    private static func rate(across: Double) -> Double {
        if across <= 60 { return 1 }
        return 0.15 + 0.85 * exp(-(across - 60) / 45)
    }

    private func changed(_ translation: CGSize) {
        var d: KnobDrag
        if let current = drag {
            d = current
        } else {
            d = KnobDrag(raw: reading.value, sent: reading.value)
            haptics.prepare()
            onTouch(true)
        }
        let dx = Double(translation.width)
        let dy = Double(translation.height)
        if d.axis == 0 {
            // The first 5 points decide the direction. Nothing turns before that, so the knob never jumps.
            if (dx * dx + dy * dy).squareRoot() >= 5 {
                d.axis = abs(dx) > abs(dy) ? 1 : 2
                d.lastAlong = d.axis == 1 ? dx : -dy
                d.moved = true
            }
            drag = d
            return
        }
        let along: Double = d.axis == 1 ? dx : -dy
        let across: Double = abs(d.axis == 1 ? dy : dx)
        let delta: Double = along - d.lastAlong
        d.lastAlong = along
        let span: Double = reading.high - reading.low
        let wanted: Double = d.raw + delta / Self.travel * span * Self.rate(across: across)
        let isAtEnd: Bool = wanted <= reading.low || wanted >= reading.high
        d.raw = min(max(wanted, reading.low), reading.high)
        if isAtEnd && !d.atEnd && delta != 0 { haptics.end() }
        d.atEnd = isAtEnd
        let next: Double = reading.snapped(d.raw)
        if next != d.sent {
            d.sent = next
            drag = d
            if reading.clicks { haptics.tick() }
            onChange(next)
        } else {
            drag = d
        }
    }

    private func finish() {
        guard let d = drag else { return }
        drag = nil
        onTouch(false)
        guard !d.moved else { return }
        let now = Date()
        if now.timeIntervalSince(lastTap) < 0.4 {
            lastTap = Date.distantPast
            if let start = reading.reset {
                haptics.tick()
                onChange(reading.snapped(start))
            }
        } else {
            lastTap = now
        }
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment:
            onChange(reading.snapped(reading.value + reading.nudge))
        case .decrement:
            onChange(reading.snapped(reading.value - reading.nudge))
        @unknown default:
            break
        }
    }
}

/// The drawn knob: a dark cap with a soft light from the top left, a pointer,
/// and around it the value as an arc or as marks, over three quarters of a circle.
struct KnobDial: View {
    /// 0 to 1 over the range.
    let fraction: Double
    let tickCount: Int
    /// Whether the arc or the marks light up as far as the value.
    let showsArc: Bool
    let size: CGFloat
    var isTurning = false
    @Environment(\.ledTint) private var tint

    private var capSize: CGFloat { (size * 0.7).rounded() }

    var body: some View {
        ZStack {
            ring
            cap
            pointer
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private var ring: some View {
        if tickCount > 1 {
            let last: Int = Int((fraction * Double(tickCount - 1)).rounded())
            KnobTicks(count: tickCount, first: 0, last: tickCount - 1)
                .stroke(Panel.keyEdge, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            if showsArc {
                KnobTicks(count: tickCount, first: 0, last: last)
                    .stroke(tint.on, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            } else {
                KnobTicks(count: tickCount, first: last, last: last)
                    .stroke(tint.on, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        } else {
            arc(to: 1)
                .stroke(Color.black.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .padding(2)
                .rotationEffect(Angle.degrees(135))
            if showsArc && fraction > 0.004 {
                arc(to: fraction)
                    .stroke(tint.on, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .padding(2)
                    .rotationEffect(Angle.degrees(135))
                    .shadow(color: tint.on.opacity(0.55), radius: 3)
            }
        }
    }

    private func arc(to share: Double) -> some Shape {
        Circle().trim(from: 0, to: CGFloat(0.75 * min(max(share, 0), 1)))
    }

    private var cap: some View {
        let face = LinearGradient(colors: [Color(white: isTurning ? 0.4 : 0.34), Color(white: 0.09)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        let edge = LinearGradient(colors: [Color.white.opacity(0.45), Color.black.opacity(0.8)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        let shine = RadialGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0)],
                                   center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: capSize * 0.55)
        return Circle()
            .fill(face)
            .overlay { Circle().fill(shine) }
            .overlay { Circle().strokeBorder(edge, lineWidth: 1) }
            .frame(width: capSize, height: capSize)
            .shadow(color: Color.black.opacity(0.65), radius: 3, x: 0, y: 2)
    }

    private var pointer: some View {
        let length: CGFloat = capSize * 0.3
        return Capsule()
            .fill(Panel.lit(tint))
            .frame(width: 2.5, height: length)
            .offset(x: 0, y: -(capSize / 2 - length / 2 - 3))
            .rotationEffect(Angle.degrees(-135 + 270 * fraction))
    }
}

/// Short marks around a knob, from the lower left over the top to the lower right.
struct KnobTicks: Shape {
    /// How many marks the whole ring has.
    let count: Int
    /// The marks to draw, counted from 0.
    let first: Int
    let last: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard count > 1, first >= 0, last >= first, last < count else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer: CGFloat = min(rect.width, rect.height) / 2 - 1
        let inner: CGFloat = outer - 3.5
        for i in first...last {
            let share: CGFloat = CGFloat(i) / CGFloat(count - 1)
            let angle: CGFloat = (135 + 270 * share) * CGFloat.pi / 180
            let dx: CGFloat = cos(angle)
            let dy: CGFloat = sin(angle)
            path.move(to: CGPoint(x: center.x + inner * dx, y: center.y + inner * dy))
            path.addLine(to: CGPoint(x: center.x + outer * dx, y: center.y + outer * dy))
        }
        return path
    }
}
