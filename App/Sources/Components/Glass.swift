import SwiftUI

/// The black glass of a display: rounded, with one soft reflection and an edge that catches the light.
/// The displays put their picture on it.
struct ModeGlass<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Panel.glass
            content
            reflection
        }
        .clipShape(shape)
        .overlay { edge }
    }

    private var reflection: some View {
        Rectangle()
            .fill(LinearGradient(stops: [.init(color: .white.opacity(0.07), location: 0),
                                         .init(color: .white.opacity(0.02), location: 0.3),
                                         .init(color: .clear, location: 0.305)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .allowsHitTesting(false)
    }

    private var edge: some View {
        shape
            .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.12)],
                                         startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            .allowsHitTesting(false)
    }
}

/// What a control is being set to, shown large on the display while it is turned.
struct Readout: Equatable {
    var title: String
    var value: String
}

/// The name and value of the knob that is being turned, large on the glass.
struct ReadoutPlate: View {
    let readout: Readout?
    @Environment(\.ledTint) private var tint

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let readout = readout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(readout.title)
                        .font(Panel.mono(8.5, weight: .semibold))
                        .foregroundStyle(tint.color(0.9, white: 0.3))
                    Text(readout.value)
                        .font(Panel.mono(20, weight: .bold))
                        .foregroundStyle(tint.color(white: 0.4))
                }
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.72))
                .padding(3)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: readout != nil)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Small lettering on the glass.
struct GlassCaption: View {
    let text: String
    @Environment(\.ledTint) private var tint
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(text)
            .font(Panel.mono(8.5, weight: .semibold))
            .foregroundStyle(tint.color(0.9, white: 0.3).opacity(contrast == .increased ? 1 : 0.8))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .allowsHitTesting(false)
    }
}
