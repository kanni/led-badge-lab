import SwiftUI

/// One drag on a fader, from the finger coming down to its leaving.
private struct FaderDrag {
    /// Decided by the first few points: only a sideways drag moves the fader.
    var isMoving = false
    var isIgnored = false
    /// Where the finger was when the fader began to move, so that it never jumps.
    var origin = 0.0
    /// The value at that moment.
    let start: Double
    /// The last value that was given on.
    var sent: Double
}

/// A fader with its name and value above the track: a dark slot, lit as far as the value, and a key cap on it.
/// It moves with a sideways drag anywhere on the track. Custom, because the system slider does not fit the panel.
struct PanelFader: View {
    let title: String
    /// A letter in front of the name, for a value that a formula calls by it.
    var letter = ""
    let value: Double
    let low: Double
    let high: Double
    let step: Double
    let text: String
    var spoken: String?
    /// The fader began to move (true) or was let go (false).
    let onEditing: (Bool) -> Void
    /// Called with a value the control can take.
    let onChange: (Double) -> Void

    @Environment(\.ledTint) private var tint
    @State private var drag: FaderDrag?
    @State private var haptics = KnobHaptics()
    @GestureState private var isTouching = false

    private static let trackHeight: CGFloat = 38

    private var span: Double { max(high - low, 0.0001) }

    /// The nearest value the control can take. Steps count from the low end.
    private func snapped(_ raw: Double) -> Double {
        let stepped: Double = low + ((raw - low) / step).rounded() * step
        return JS.fixed(min(max(stepped, low), high), 4)
    }

    /// How many places the fader clicks into. 0 when they are too many to mark.
    private var stops: Int {
        let steps: Double = (span / step).rounded()
        return steps <= 12 ? Int(steps) + 1 : 0
    }

    var body: some View {
        VStack(spacing: 0) {
            lettering
                .frame(height: 16)
            GeometryReader { proxy in
                track(width: proxy.size.width)
            }
            .frame(height: PanelFader.trackHeight)
        }
        .onChange(of: isTouching) { _, touching in
            // Also reached when the system takes the touch away, which does not end the drag in the usual way.
            if !touching { finish() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(letter.isEmpty ? title : "\(title), \(letter)"))
        .accessibilityValue(Text(spoken ?? text))
        .accessibilityAdjustableAction { direction in
            adjust(direction)
        }
        .accessibilityShowsLargeContentViewer {
            Text(title + " " + text)
        }
    }

    private var lettering: some View {
        HStack(spacing: 6) {
            if !letter.isEmpty {
                Text(letter)
                    .font(Panel.mono(11))
                    .foregroundStyle(Panel.lit(tint))
                    .frame(width: 16, height: 16)
                    .background(Panel.glass, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
            }
            Text(title.uppercased())
                .font(Panel.text(10))
                .foregroundStyle(Panel.label)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            Text(text)
                .font(Panel.mono(12))
                .foregroundStyle(Panel.lit(tint))
        }
        .lineLimit(1)
        .padding(.horizontal, 2)
    }

    private func track(width: CGFloat) -> some View {
        let travel: CGFloat = max(width - FaderTrack.capWidth, 1)
        let share: Double = min(max((value - low) / span, 0), 1)
        // A range with a zero inside lights up from there, so that it shows which way the value leans.
        let zero: Double = low < 0 && high > 0 ? -low / span : 0
        return FaderTrack(share: share, zero: zero, stops: stops, travel: travel, isMoving: drag?.isMoving ?? false)
            .frame(width: width, height: PanelFader.trackHeight)
            .contentShape(Rectangle())
            .highPriorityGesture(moving(travel: Double(travel)))
    }

    private func moving(travel: Double) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in
                touching = true
            }
            .onChanged { event in
                changed(event.translation, travel: travel)
            }
            .onEnded { _ in
                finish()
            }
    }

    private func changed(_ translation: CGSize, travel: Double) {
        var d: FaderDrag = drag ?? FaderDrag(start: value, sent: value)
        if d.isIgnored { return }
        let dx = Double(translation.width)
        let dy = Double(translation.height)
        if !d.isMoving {
            if (dx * dx + dy * dy).squareRoot() >= 4 {
                if abs(dx) >= abs(dy) {
                    d.isMoving = true
                    d.origin = dx
                    haptics.prepare()
                    onEditing(true)
                } else {
                    d.isIgnored = true
                }
            }
            drag = d
            return
        }
        let raw: Double = d.start + (dx - d.origin) / travel * span
        let next: Double = snapped(raw)
        guard next != d.sent else { return }
        d.sent = next
        drag = d
        if stops > 0 { haptics.tick() }
        onChange(next)
    }

    private func finish() {
        guard let d = drag else { return }
        drag = nil
        if d.isMoving { onEditing(false) }
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        let next: Double
        switch direction {
        case .increment: next = snapped(value + step)
        case .decrement: next = snapped(value - step)
        @unknown default: return
        }
        if next != value { onChange(next) }
    }
}

/// The drawn fader: the slot with its marks, the lit part, and the cap.
private struct FaderTrack: View {
    /// Where the cap stands, and where the lit part starts, 0 to 1 over the range.
    let share: Double
    let zero: Double
    /// How many marks to draw. 0 for none.
    let stops: Int
    /// How far the cap can move, in points.
    let travel: CGFloat
    let isMoving: Bool
    @Environment(\.ledTint) private var tint
    @Environment(\.isEnabled) private var isEnabled

    static let capWidth: CGFloat = 30
    private static let capHeight: CGFloat = 26

    var body: some View {
        let inset: CGFloat = FaderTrack.capWidth / 2
        let place: CGFloat = travel * CGFloat(share)
        let from: CGFloat = zero > 0 ? inset + travel * CGFloat(zero) : 2
        let to: CGFloat = inset + place
        ZStack(alignment: .leading) {
            if stops > 1 {
                FaderMarks(count: stops)
                    .stroke(Panel.keyEdge, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .padding(.horizontal, inset)
                    .frame(height: 24)
            }
            slot
            Capsule()
                .fill(tint.on)
                .frame(width: max(abs(to - from), 0), height: 4)
                .shadow(color: tint.on.opacity(0.6), radius: 3)
                .offset(x: min(from, to))
            cap
                .offset(x: place)
        }
        .frame(maxHeight: .infinity)
        .opacity(isEnabled ? 1 : 0.38)
    }

    private var slot: some View {
        Capsule()
            .fill(Color.black.opacity(0.75))
            .overlay {
                Capsule()
                    .strokeBorder(LinearGradient(colors: [Color.black, Color.white.opacity(0.16)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .frame(height: 8)
    }

    private var cap: some View {
        PanelKeyFace(isPressed: isMoving)
            .overlay {
                Capsule()
                    .fill(Panel.lit(tint))
                    .frame(width: 2.5, height: 14)
            }
            .frame(width: FaderTrack.capWidth, height: FaderTrack.capHeight)
            .shadow(color: Color.black.opacity(0.65), radius: 3, x: 0, y: 2)
    }
}

/// Short marks above and below the slot of a fader, one for each place it clicks into.
private struct FaderMarks: Shape {
    let count: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard count > 1 else { return path }
        for i in 0..<count {
            let x: CGFloat = rect.minX + rect.width * CGFloat(i) / CGFloat(count - 1)
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.minY + 4))
            path.move(to: CGPoint(x: x, y: rect.maxY - 4))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        return path
    }
}
