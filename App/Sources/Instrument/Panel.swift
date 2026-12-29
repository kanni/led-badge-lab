import SwiftUI

/// The colours, lettering and key faces of the instrument panel.
/// The panel is dark in light and dark mode alike; everything that glows takes the colour of the LEDs.
enum Panel {
    /// The dark panel.
    static let background = Color(red: 0.075, green: 0.08, blue: 0.095)
    /// Display black.
    static let glass = Color(red: 0.016, green: 0.016, blue: 0.022)
    /// Key face.
    static let key = Color(red: 0.165, green: 0.172, blue: 0.195)
    static let keyEdge = Color(red: 0.3, green: 0.31, blue: 0.34)
    /// Light grey text on the panel.
    static let label = Color(red: 0.82, green: 0.83, blue: 0.86)
    /// Disabled and secondary text.
    static let dim = Color(red: 0.45, green: 0.46, blue: 0.5)

    /// Panel lettering.
    static func text(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.system(size: size, weight: weight, design: .default)
    }

    /// Read-outs.
    static func mono(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.system(size: size, weight: weight, design: .monospaced)
    }

    // MARK: More names, used by the controls

    /// The recessed box around a group of controls.
    static let well = Color(red: 0.055, green: 0.058, blue: 0.07)
    /// The face of the one key that sends: neutral, so that it works with every colour.
    static let sendFace = Color(red: 0.8, green: 0.81, blue: 0.83)
    static let sendText = Color(red: 0.08, green: 0.085, blue: 0.1)

    /// The colour of lit lettering: the LED colour with some white, more for the colours that are dark on black.
    static func lit(_ tint: LEDTint) -> Color {
        let c = tint.lit
        let luminance: Double = 0.2126 * c.red + 0.7152 * c.green + 0.0722 * c.blue
        let share: Double = min(max(0.25 + (0.75 - luminance) * 0.6, 0.2), 0.5)
        return tint.color(white: share)
    }

    static let corner: CGFloat = 7
    static let spacing: CGFloat = 6
    static let keySpacing: CGFloat = 5
}

/// The face of a key: a flat dark cap with a thin edge that catches the light. Darker when pressed, dim when disabled.
struct PanelKeyStyle: ButtonStyle {
    /// A lit key carries a line in the LED colour along its lower edge.
    var isLit = false
    /// The send key has a light face.
    var isLight = false

    func makeBody(configuration: Configuration) -> some View {
        PanelKeyBody(label: configuration.label, isPressed: configuration.isPressed, isLit: isLit, isLight: isLight)
    }
}

private struct PanelKeyBody: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let isLit: Bool
    let isLight: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PanelKeyFace(isPressed: isPressed, isLit: isLit, isLight: isLight))
            .opacity(isEnabled ? 1 : 0.38)
            .contentShape(Rectangle())
    }
}

/// The drawn key cap, also used under the label of a menu, which is not a plain button.
struct PanelKeyFace: View {
    var isPressed = false
    var isLit = false
    var isLight = false
    @Environment(\.ledTint) private var tint

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
    }

    private var fill: LinearGradient {
        let top: Color
        let bottom: Color
        if isLight {
            top = isPressed ? Color(white: 0.62) : Color(white: 0.9)
            bottom = isPressed ? Color(white: 0.66) : Color(white: 0.72)
        } else {
            top = isPressed ? Color(red: 0.1, green: 0.105, blue: 0.12) : Color(red: 0.2, green: 0.208, blue: 0.235)
            bottom = isPressed ? Color(red: 0.12, green: 0.125, blue: 0.14) : Color(red: 0.135, green: 0.14, blue: 0.16)
        }
        return LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    private var edge: LinearGradient {
        let top: Color = isLight ? Color.white.opacity(0.9) : Color.white.opacity(isPressed ? 0.08 : 0.2)
        let bottom: Color = isLight ? Color.black.opacity(0.35) : Color.black.opacity(0.6)
        return LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        shape
            .fill(fill)
            .overlay { shape.strokeBorder(edge, lineWidth: 1) }
            .overlay(alignment: .bottom) { litLine }
    }

    @ViewBuilder
    private var litLine: some View {
        if isLit {
            Capsule()
                .fill(tint.on)
                .frame(height: 2)
                .padding(.horizontal, 8)
                .padding(.bottom, 3)
                .shadow(color: tint.on.opacity(0.7), radius: 3)
        }
    }
}

/// The small lamp on a key: a lit bar in the LED colour when on, a dark outlined bar when off.
struct PanelLamp: View {
    let isOn: Bool
    var width: CGFloat = 18
    @Environment(\.ledTint) private var tint

    var body: some View {
        ZStack {
            if isOn {
                Capsule()
                    .fill(tint.color(white: 0.25))
                    .shadow(color: tint.on.opacity(0.9), radius: 4)
            } else {
                Capsule()
                    .fill(Color.black.opacity(0.55))
                Capsule()
                    .strokeBorder(Panel.keyEdge, lineWidth: 1)
            }
        }
        .frame(width: width, height: 5)
        .accessibilityHidden(true)
    }
}

/// A recessed box around a group of controls.
struct PanelWell: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return content
            .background(Panel.well, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.07), lineWidth: 1) }
    }
}

extension View {
    func panelWell() -> some View {
        modifier(PanelWell())
    }
}
