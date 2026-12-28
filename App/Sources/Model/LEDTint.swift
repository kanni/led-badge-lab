import Foundation

/// The colour of the LEDs on the user's badge. It only changes how the app draws them:
/// the badge itself gets on and off, and its LEDs have one fixed colour.
enum LEDTint: String, CaseIterable, Identifiable {
    case yellow, red, green, blue, purple, white

    var id: String { rawValue }

    var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// Red, green and blue of a lit LED, from 0 to 1.
    var lit: (red: Double, green: Double, blue: Double) {
        switch self {
        case .yellow: return (1, 0.78, 0.05)
        case .red: return (1, 0.23, 0.19)
        case .green: return (0.2, 0.93, 0.32)
        case .blue: return (0.25, 0.52, 1)
        case .purple: return (0.7, 0.3, 1)
        case .white: return (0.9, 0.94, 1)
        }
    }
}
