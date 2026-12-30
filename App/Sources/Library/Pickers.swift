import SwiftUI

/// All shapes, for the 3D layer being edited. A tap loads one; the sheet stays open to try another.
struct ShapePicker: View {
    let model: LabModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: LabModel) {
        self.model = model
    }

    var body: some View {
        PanelSheet(title: "SHAPES", name: "Shapes", detents: [.medium, .large]) {
            BrowserTiles(model: model,
                         sections: [BrowserCatalog.shapes()],
                         isActive: scenePhase == .active,
                         moves: !reduceMotion)
        }
    }
}

/// All fonts, each showing the start of the user's own text, for the text layer being edited.
struct FontPicker: View {
    let model: LabModel
    @State private var showsLicenses = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: LabModel) {
        self.model = model
    }

    var body: some View {
        PanelSheet(title: showsLicenses ? "FONT LICENSES" : "FONTS",
                   name: showsLicenses ? "Font Licenses" : "Fonts",
                   detents: [.medium, .large]) {
            VStack(spacing: 0) {
                if showsLicenses {
                    FontLicensesScreen()
                } else {
                    BrowserTiles(model: model,
                                 sections: [BrowserCatalog.fonts(for: model)],
                                 isActive: scenePhase == .active,
                                 moves: !reduceMotion)
                }
                PanelLine()
                licensesKey
                    .frame(height: 40)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
        }
    }

    private var licensesKey: some View {
        PanelActionKey(title: showsLicenses ? "BACK TO THE FONTS" : "FONT LICENSES",
                       name: showsLicenses ? "Back to the Fonts" : "Font Licenses",
                       symbol: showsLicenses ? "chevron.left" : nil) {
            showsLicenses.toggle()
        }
    }
}
