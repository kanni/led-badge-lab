import Foundation

/// What the badge lies on in the app icon. In the last one the icon itself is the badge.
enum AppIconDesign: String, CaseIterable, Identifiable {
    case studio, fabric, denim, olive, badge

    var id: String { rawValue }

    var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// The app icons to choose from: every design in every LED color.
/// The system remembers which one is in use, so the store does not.
/// scripts/install_icons.py makes the pictures that these names stand for.
struct AppIconChoice: Hashable, Identifiable {
    let design: AppIconDesign
    let color: LEDTint

    /// The app's main icon.
    static let main = AppIconChoice(design: .studio, color: .yellow)

    static let all = AppIconDesign.allCases.flatMap { choices(in: $0) }

    static func choices(in design: AppIconDesign) -> [AppIconChoice] {
        LEDTint.allCases.map { AppIconChoice(design: design, color: $0) }
    }

    var id: String { design.name + "-" + color.name }

    /// The name the system knows the icon by. Nil stands for the app's main icon.
    var alternateName: String? { self == .main ? nil : "AppIcon-" + id }

    /// The picture for the settings, because an app icon itself can not be loaded as an image.
    var previewName: String { "IconPreview-" + id }
}

extension AppIconChoice {
    /// The choice for the name the system reports. Nil if this version does not know that icon.
    init?(alternateName: String?) {
        guard let choice = Self.all.first(where: { $0.alternateName == alternateName }) else { return nil }
        self = choice
    }
}
