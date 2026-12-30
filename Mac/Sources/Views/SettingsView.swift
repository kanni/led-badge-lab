import SwiftUI

/// What is set once and then left alone: the LED color.
@MainActor
struct SettingsView: View {
    @AppStorage("ledTint") private var ledTint = LEDTint.yellow

    var body: some View {
        SettingsGroup(title: "COLOR",
                      name: "LED Color",
                      note: Text("This only changes how the app draws the badge. The LEDs on the badge keep their own color.")) {
            ColourLampRow(selected: ledTint) { tint in
                ledTint = tint
            }
        }
        .padding(16)
        .frame(width: 400)
        .background(Panel.background)
        .preferredColorScheme(.dark)
    }
}
