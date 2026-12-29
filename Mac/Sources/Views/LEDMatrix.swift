import SwiftUI

/// The colours of the badge itself. They do not follow light and dark mode, because the badge does not.
enum LEDColor {
    static let panel = Color.black
    static let frame = Color(white: 0.36)
}

extension LEDTint {
    /// The lit colour, darker below a strength of 1, and mixed with white by `white`.
    func color(_ strength: Double = 1, white: Double = 0) -> Color {
        func channel(_ value: Double) -> Double { (value + (1 - value) * white) * strength }
        return Color(red: channel(lit.red), green: channel(lit.green), blue: channel(lit.blue))
    }

    var on: Color { color() }
}

private struct LEDTintKey: EnvironmentKey {
    static let defaultValue = LEDTint.yellow
}

extension EnvironmentValues {
    /// The colour of the LEDs on the user's badge.
    var ledTint: LEDTint {
        get { self[LEDTintKey.self] }
        set { self[LEDTintKey.self] = newValue }
    }
}

/// The badge: small tilted LED chips behind a clear cover, in a slim black frame.
/// Custom, because no system control shows a dot matrix. Drawn exactly as in the iOS app.
struct LEDMatrix: View {
    let frame: Frame?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.ledTint) private var tint

    /// Black margin between the LEDs and the frame.
    private static let border: CGFloat = 6
    static let outer = RoundedRectangle(cornerRadius: 12, style: .continuous)

    /// The height of the whole badge, frame included, when it is this wide.
    static func height(forWidth width: CGFloat) -> CGFloat {
        let edge = 2 * (border + 4)
        return (width - edge) * CGFloat(Badge.height) / CGFloat(Badge.width) + edge
    }
    private static let window = RoundedRectangle(cornerRadius: 8, style: .continuous)

    var body: some View {
        Color.clear
        .aspectRatio(CGFloat(Badge.width) / CGFloat(Badge.height), contentMode: .fit)
        .padding(Self.border)
        .overlay {
            // The canvas covers the border as well, so that the glow of the outer LEDs is not cut off.
            Canvas { context, size in
                context.translateBy(x: Self.border, y: Self.border)
                draw(in: &context, cell: (size.width - 2 * Self.border) / CGFloat(Badge.width))
            }
        }
        .background(LEDColor.panel, in: Self.window)
        .overlay { cover }
        .padding(4)
        .background(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.09)], startPoint: .top, endPoint: .bottom),
                    in: Self.outer)
        .overlay { Self.outer.strokeBorder(Color(white: 0.34), lineWidth: 0.5) }
    }

    /// The clear cover: one soft reflection, and an edge that catches the light.
    private var cover: some View {
        Self.window
            .fill(LinearGradient(stops: [.init(color: .white.opacity(0.13), location: 0),
                                         .init(color: .white.opacity(0.04), location: 0.34),
                                         .init(color: .clear, location: 0.345)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Self.window.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.18)],
                                                        startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            }
            .allowsHitTesting(false)
    }

    private func isLit(_ x: Int, _ y: Int) -> Bool {
        guard let frame = frame, x >= 0, x < min(Badge.width, frame.count), y >= 0, y < Badge.height else { return false }
        return (frame[x] >> UInt16(y)) & 1 != 0
    }

    private func draw(in context: inout GraphicsContext, cell: CGFloat) {
        // One chip around the origin, leaning to the right like the ones on the badge.
        let lean = CGAffineTransform(rotationAngle: .pi / 6)
        func chip(_ width: CGFloat, _ height: CGFloat) -> Path {
            let rect = CGRect(x: -width * cell / 2, y: -height * cell / 2, width: width * cell, height: height * cell)
            return Path(roundedRect: rect, cornerRadius: cell * 0.09).applying(lean)
        }
        let body = chip(0.4, 0.74)
        let bright = chip(0.52, 0.8)
        let core = chip(0.26, 0.42)

        var far = Path(), near = Path(), lit = Path(), cores = Path(), halo = Path(), glow = Path()
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let center = CGPoint(x: (CGFloat(x) + 0.5) * cell, y: (CGFloat(y) + 0.5) * cell)
                let place = CGAffineTransform(translationX: center.x, y: center.y)
                if isLit(x, y) {
                    lit.addPath(bright, transform: place)
                    cores.addPath(core, transform: place)
                    halo.addEllipse(in: CGRect(x: center.x - cell * 0.62, y: center.y - cell * 0.62, width: cell * 1.24, height: cell * 1.24))
                    glow.addEllipse(in: CGRect(x: center.x - cell, y: center.y - cell, width: cell * 2, height: cell * 2))
                } else if isLit(x - 1, y) || isLit(x + 1, y) || isLit(x, y - 1) || isLit(x, y + 1) {
                    near.addPath(body, transform: place)
                } else {
                    far.addPath(body, transform: place)
                }
            }
        }
        let lift: Double = contrast == .increased ? 0.14 : 0
        context.fill(glow, with: .color(tint.color().opacity(0.14)))
        context.fill(halo, with: .color(tint.color().opacity(0.3)))
        context.fill(far, with: .color(tint.color(0.2 + lift, white: 0.25)))
        context.fill(near, with: .color(tint.color(0.34 + lift, white: 0.08)))
        context.fill(lit, with: .color(tint.on))
        context.fill(cores, with: .color(tint.color(white: 0.75)))
    }
}
