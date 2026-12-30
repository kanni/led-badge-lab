import SwiftUI

/// The look of the panel for a system form or list: the dark panel behind it, and everything
/// that the system would draw in the accent colour drawn in the colour of the LEDs.
/// The rows get their recessed background from `PanelSection`, or from `panelRow()`.
private struct PanelFormLook: ViewModifier {
    @Environment(\.ledTint) private var tint

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Panel.background.ignoresSafeArea())
            .tint(Panel.lit(tint))
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// Gives a form or a list the look of the panel.
    func panelForm() -> some View {
        modifier(PanelFormLook())
    }

    /// The recessed background of the rows of a form. For a section that `PanelSection` does not fit.
    func panelRow() -> some View {
        listRowBackground(Panel.well)
    }
}

/// The caption above a group of rows, in the small lettering of the panel.
struct PanelFormHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(Panel.text(10))
            .kerning(1.2)
            .foregroundStyle(Panel.dim)
            .textCase(nil)
    }
}

/// A group of rows in a form, with an optional caption above and a note below.
struct PanelSection<Content: View>: View {
    private let title: String
    private let note: String
    private let content: Content

    init(_ title: String = "", note: String = "", @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        Section {
            content
        } header: {
            if !title.isEmpty {
                PanelFormHeader(title: title)
            }
        } footer: {
            if !note.isEmpty {
                Text(note)
            }
        }
        .panelRow()
    }
}

/// One line of text to type, in the lettering of a read-out on black glass.
struct PanelTextField: View {
    /// What the field is for. Shown while it is empty, and said by VoiceOver.
    let name: String
    @Binding var text: String
    /// Called when return is pressed.
    let onCommit: () -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        TextField(name, text: $text)
            .font(Panel.mono(15, weight: .medium))
            .foregroundStyle(Panel.lit(tint))
            .tint(Panel.lit(tint))
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit(onCommit)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .background(Panel.glass, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
            .accessibilityLabel(Text(name))
    }
}

/// A system slider with its name and value above it, for the rows of a form.
struct ValueSlider: View {
    let title: String
    let value: Double
    let low: Double
    let high: Double
    let step: Double
    let text: String
    var spoken: String?
    let onEditing: (Bool) -> Void
    let onChange: (Double) -> Void
    @Environment(\.ledTint) private var tint

    private var snapped: Binding<Double> {
        Binding(
            get: { min(max(value, low), high) },
            set: { raw in
                // Steps count from the low end, as they did in the web version.
                let stepped = low + ((raw - low) / step).rounded() * step
                let tidy = JS.fixed(min(max(stepped, low), high), 4)
                if tidy != value { onChange(tidy) }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 8)
                Text(text)
                    .font(Panel.mono(13, weight: .medium))
                    .foregroundStyle(Panel.lit(tint))
            }
            .accessibilityHidden(true)
            slider
                .accessibilityLabel(title)
                .accessibilityValue(spoken ?? text)
        }
    }

    @ViewBuilder
    private var slider: some View {
        // Few steps: let the system snap, and mark them where it does so. Many steps: a smooth slider.
        if (high - low) / step <= 12 {
            Slider(value: snapped, in: low...high, step: step, onEditingChanged: onEditing)
        } else {
            Slider(value: snapped, in: low...high, onEditingChanged: onEditing)
        }
    }
}

enum ValueText {
    static func plain(_ v: Double) -> String { Editing.number(v) }
    static func degrees(_ v: Double) -> String { Editing.number(v) + "°" }
    static func percent(_ v: Double) -> String { "\(Int(JS.round(v)))%" }
}
