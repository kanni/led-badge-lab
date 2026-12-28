import Foundation

/// The app icons to choose from. The system remembers which one is in use, so the store does not.
/// scripts/install_icons.py makes the pictures that these names stand for.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case yellow, red, green, blue, purple, white

    var id: String { rawValue }

    var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// The name the system knows the icon by. Nil stands for the app's main icon.
    var alternateName: String? { self == .yellow ? nil : "AppIcon-" + name }

    /// The picture for the settings, because an app icon itself can not be loaded as an image.
    var previewName: String { "IconPreview-" + name }

    /// The choice for the name the system reports. Nil if this version does not know that icon.
    init?(alternateName: String?) {
        guard let choice = Self.allCases.first(where: { $0.alternateName == alternateName }) else { return nil }
        self = choice
    }
}
