import SwiftUI

/// The tabs of the app.
enum AppTab: String, CaseIterable, Identifiable {
    case create
    case library
    case live
    case settings

    var id: String { rawValue }
}

/// A mode of the app that can be switched off in Settings. A mode that is off shows nowhere.
struct AppMode: Identifiable {
    let id: String
    /// As the panel letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
    /// One sentence about what it does.
    let note: String
}

/// The modes that can be switched off, by id. A new mode is one more entry in `all`,
/// and whatever it adds to the app asks `LabModel.isEnabled` with its id.
enum AppModes {
    static let live = "live"
    static let camera = "live.camera"
    static let subtitles = "live.subtitles"
    static let doom = "live.doom"

    static let all: [AppMode] = [
        AppMode(id: live, title: "LIVE", name: "Live",
                note: "The Live tab, where the badge follows the phone. It needs the custom firmware."),
        AppMode(id: camera, title: "CAMERA", name: "Camera", note: "Live: the badge shows a part of the camera's picture."),
        AppMode(id: subtitles, title: "SUBTITLES", name: "Subtitles", note: "Live: the badge shows what you say."),
        AppMode(id: doom, title: "DOOM", name: "Doom", note: "Live: play Doom, and the badge shows a strip of the game.")
    ]
}

/// One part of the app with a tab of its own: its name, its symbol, when it shows, and its screen.
/// A new part of the app is one more entry in `AppFeatures.all`; nothing else needs to know about it.
struct AppFeature: Identifiable {
    let tab: AppTab
    let title: String
    /// The SF Symbol on the tab bar.
    let symbol: String
    /// Whether the tab shows at all: a mode may be switched off.
    let isAvailable: (LabModel) -> Bool
    /// Why a tab that shows can not open now, in words for the user. Nil when it can.
    var obstacle: (LabModel) -> String? = { _ in nil }
    /// True if the screens of the tab say themselves how sending is going. For the others the frame of the app does.
    var showsOwnStatus = false
    /// The root of the tab. It brings its own navigation stack.
    let screen: (LabModel) -> AnyView

    var id: AppTab { tab }
}

enum AppFeatures {
    static let all: [AppFeature] = [
        AppFeature(tab: .create, title: "Create", symbol: "dial.medium",
                   isAvailable: { _ in true },
                   showsOwnStatus: true,
                   screen: { AnyView(CreateTab(model: $0)) }),
        AppFeature(tab: .library, title: "Library", symbol: "square.grid.2x2",
                   isAvailable: { _ in true },
                   screen: { AnyView(LibraryTab(model: $0)) }),
        AppFeature(tab: .live, title: "Live", symbol: "dot.radiowaves.left.and.right",
                   isAvailable: { $0.isEnabled(AppModes.live) && !$0.live.availableSources.isEmpty },
                   obstacle: { AppFeatures.liveObstacle($0) },
                   showsOwnStatus: true,
                   screen: { AnyView(LiveTab(model: $0)) }),
        AppFeature(tab: .settings, title: "Settings", symbol: "gearshape",
                   isAvailable: { _ in true },
                   screen: { AnyView(SettingsTab(model: $0)) })
    ]

    private static func liveObstacle(_ model: LabModel) -> String? {
        if model.isLive { return nil }
        // Only the lean firmware shows frames as they come.
        if model.firmware != .lean { return "Live needs the custom firmware on the badge." }
        if model.send.isSending { return "Live can open when sending has ended." }
        return nil
    }

    /// The tabs that show now, in their order on the tab bar.
    static func shown(for model: LabModel) -> [AppFeature] {
        all.filter { $0.isAvailable(model) }
    }
}
