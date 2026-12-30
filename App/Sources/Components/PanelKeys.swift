import SwiftUI

/// One key with lettering, a symbol, or both. Every plain key of the panel is one of these,
/// so that they all share one size of lettering and one way of speaking to VoiceOver.
struct PanelActionKey: View {
    /// As the key letters it. Empty for a key that only shows its symbol.
    let title: String
    /// As VoiceOver says it.
    let name: String
    var symbol: String? = nil
    var size: CGFloat = 11
    var isLit = false
    /// The light face of the one main key of a screen.
    var isLight = false
    var hint = ""
    let action: () -> Void
    @Environment(\.ledTint) private var tint

    private var ink: Color {
        if isLight { return Panel.sendText }
        return isLit ? Panel.lit(tint) : Panel.label
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol = symbol {
                    Image(systemName: symbol)
                        .font(.system(size: size + 2, weight: .bold))
                        .accessibilityHidden(true)
                }
                if !title.isEmpty {
                    Text(title)
                        .font(Panel.text(size))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 4)
        }
        .buttonStyle(PanelKeyStyle(isLit: isLit, isLight: isLight))
        .accessibilityLabel(Text(name))
        .accessibilityHint(Text(hint))
        .accessibilityAddTraits(isLit ? .isSelected : [])
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
        #endif
    }
}

/// One of the choices of `ChoiceKeys`.
struct ChoiceOption<Value: Hashable>: Identifiable {
    let value: Value
    /// As the key letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
    var symbol: String? = nil

    var id: Value { value }
}

/// A row of keys of which one is lit: the kind of a layer, the firmware, the tabs of the library.
/// The keys share the width evenly. Give the row its height from outside.
struct ChoiceKeys<Value: Hashable>: View {
    let options: [ChoiceOption<Value>]
    /// Nil when none of them applies.
    let selected: Value?
    /// A small lamp in front of the lettering, for choices that are switches rather than places.
    var showsLamp = false
    var size: CGFloat = 11
    let action: (Value) -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        HStack(spacing: Panel.keySpacing) {
            ForEach(options) { option in
                key(option)
            }
        }
    }

    private func key(_ option: ChoiceOption<Value>) -> some View {
        let isOn: Bool = selected.map { $0 == option.value } ?? false
        return Button {
            action(option.value)
        } label: {
            HStack(spacing: 6) {
                if showsLamp {
                    PanelLamp(isOn: isOn)
                }
                if let symbol = option.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: size + 2, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(option.title)
                    .font(Panel.text(size))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(isOn ? Panel.lit(tint) : Panel.label)
            .padding(.horizontal, 4)
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(option.name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Text(option.name)
        }
        #endif
    }
}
