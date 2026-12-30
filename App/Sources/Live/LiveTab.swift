import SwiftUI

/// The Live tab: the instrument with the badge following the phone.
struct LiveTab: View {
    let model: LabModel

    init(model: LabModel) {
        self.model = model
    }

    var body: some View {
        NavigationStack {
            InstrumentScreen(model: model, content: .live)
                .panelRoot()
        }
    }
}
