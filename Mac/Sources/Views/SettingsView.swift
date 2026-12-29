import SwiftUI

/// What is set once and then left alone: the LED color.
@MainActor
struct SettingsView: View {
    @AppStorage("ledTint") private var ledTint = LEDTint.yellow

    var body: some View {
        Form {
            Section {
                ForEach(LEDTint.allCases) { tint in
                    Button {
                        ledTint = tint
                    } label: {
                        HStack(spacing: 12) {
                            LEDSwatch(tint: tint)
                            Text(tint.name)
                            Spacer(minLength: 0)
                            if tint == ledTint {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tint == ledTint ? .isSelected : [])
                }
            } header: {
                Text("LED Color")
            } footer: {
                Text("This only changes how the app draws the badge. The LEDs on the badge keep their own color.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 360, height: 340)
    }
}

/// A dot in the color of a lit LED. The edge keeps white visible on a white row.
private struct LEDSwatch: View {
    let tint: LEDTint

    var body: some View {
        Circle()
            .fill(tint.on)
            .overlay { Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1) }
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }
}
