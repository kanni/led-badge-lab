import SwiftUI

/// A titled group on the settings panel: a caption, a recessed box with the controls, and a note below.
struct SettingsGroup<Content: View>: View {
    let title: String
    let name: String
    let note: Text
    let content: Content

    init(title: String, name: String, note: Text, @ViewBuilder content: () -> Content) {
        self.title = title
        self.name = name
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(Panel.text(10))
                .foregroundStyle(Panel.dim)
                .padding(.leading, 4)
                .accessibilityLabel(Text(name))
                .accessibilityAddTraits(.isHeader)
            content
                .padding(10)
                .frame(maxWidth: .infinity)
                .panelWell()
            note
                .font(Panel.text(11, weight: .regular))
                .foregroundStyle(Panel.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }
}

/// The six lamps, one for each colour. The lamp in use has a ring and a check mark.
struct ColourLampRow: View {
    let selected: LEDTint
    let choose: (LEDTint) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(LEDTint.allCases) { tint in
                ColourLampKey(tint: tint, isSelected: tint == selected) {
                    choose(tint)
                }
            }
        }
    }
}

/// One round lamp with the name of its colour. Drawn in its own colour, whatever the colour in use is.
struct ColourLampKey: View {
    let tint: LEDTint
    let isSelected: Bool
    let action: () -> Void

    private static let side: CGFloat = 44

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                lamp
                Text(tint.name.uppercased())
                    .font(Panel.text(8.5))
                    .foregroundStyle(isSelected ? Panel.label : Panel.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tint.name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(tint.name)
        }
    }

    private var glass: RadialGradient {
        RadialGradient(colors: [tint.color(white: 0.6), tint.on, tint.color(0.6)],
                       center: UnitPoint(x: 0.38, y: 0.3),
                       startRadius: 0,
                       endRadius: Self.side * 0.6)
    }

    private var lamp: some View {
        ZStack {
            Circle()
                .fill(glass)
                .shadow(color: tint.on.opacity(isSelected ? 0.85 : 0.3), radius: isSelected ? 7 : 3)
                .padding(5)
            Circle()
                .strokeBorder(Color.black.opacity(0.45), lineWidth: 1)
                .padding(5)
            if isSelected {
                Circle()
                    .strokeBorder(Panel.label, lineWidth: 2)
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Panel.sendText)
            }
        }
        .frame(width: Self.side, height: Self.side)
    }
}

/// The four icon designs, each drawn in the colour in use. The design in use has a ring and a check mark.
struct IconDesignRow: View {
    let color: LEDTint
    let selected: AppIconDesign
    let choose: (AppIconDesign) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(AppIconDesign.allCases) { design in
                IconDesignKey(choice: AppIconChoice(design: design, color: color), isSelected: design == selected) {
                    choose(design)
                }
            }
        }
    }
}

/// One app icon with the name of its design.
struct IconDesignKey: View {
    let choice: AppIconChoice
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    /// A little smaller than an icon on the Home Screen, with the same share of rounding.
    private static let side: CGFloat = 54
    private static let corner: CGFloat = 12

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                picture
                HStack(spacing: 3) {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .heavy))
                    }
                    Text(choice.design.name.uppercased())
                        .font(Panel.text(8.5))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(isSelected ? Panel.label : Panel.dim)
            }
            .padding(.top, 5)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.38)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(choice.design.name) App Icon"))
        .accessibilityValue(Text(choice.color.name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(choice.design.name)
        }
    }

    private var picture: some View {
        Image(choice.previewName)
            .resizable()
            .frame(width: Self.side, height: Self.side)
            .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Self.corner + 4, style: .continuous)
                        .strokeBorder(Panel.label, lineWidth: 2)
                        .padding(-4)
                }
            }
    }
}

/// Two keys of which one is lit: the firmware of the badge.
struct FirmwareKeys: View {
    let firmware: Firmware
    let choose: (Firmware) -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        HStack(spacing: Panel.keySpacing) {
            key("ORIGINAL", name: "Original Firmware", value: .original)
            key("CUSTOM", name: "Custom Firmware", value: .lean)
        }
        .frame(height: 44)
    }

    private func key(_ title: String, name: String, value: Firmware) -> some View {
        let isOn: Bool = firmware == value
        return Button {
            choose(value)
        } label: {
            HStack(spacing: 8) {
                PanelLamp(isOn: isOn)
                Text(title)
                    .font(Panel.text(11))
                    .foregroundStyle(isOn ? Panel.lit(tint) : Panel.label)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}

/// Two keys of which one is lit: how fast to send.
struct SendingKeys: View {
    let careful: Bool
    let choose: (Bool) -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        HStack(spacing: Panel.keySpacing) {
            key("FAST", name: "Fast", value: false)
            key("CAREFUL", name: "Careful", value: true)
        }
        .frame(height: 44)
    }

    private func key(_ title: String, name: String, value: Bool) -> some View {
        let isOn: Bool = careful == value
        return Button {
            choose(value)
        } label: {
            HStack(spacing: 8) {
                PanelLamp(isOn: isOn)
                Text(title)
                    .font(Panel.text(11))
                    .foregroundStyle(isOn ? Panel.lit(tint) : Panel.label)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}
