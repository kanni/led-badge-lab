import SwiftUI

/// The badge at the top of the Create panel, in a housing with a wider lower edge that carries two keys:
/// one keeps the design, one shares it. The LEDs are as large as in every other place, and none is covered.
struct BadgeHousing: View {
    let model: LabModel
    /// Called for a tap on the free middle of the lower edge, right above the drawer's tab.
    let onPull: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    /// What the housing adds below the badge.
    static let lowerEdge: CGFloat = 31
    private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    init(model: LabModel, onPull: @escaping () -> Void) {
        self.model = model
        self.onPull = onPull
    }

    var body: some View {
        VStack(spacing: 0) {
            // The badge brings a frame of its own, 4 points wide. The housing takes its place.
            LEDPreview(model: model, isActive: scenePhase == .active)
                .clipShape(Self.shape.inset(by: 4))
                .fixedSize(horizontal: false, vertical: true)
            keys
        }
        .background {
            Self.shape
                .fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.1)], startPoint: .top, endPoint: .bottom))
                .overlay { Self.shape.strokeBorder(Color(white: 0.34), lineWidth: 0.5) }
        }
    }

    private var keys: some View {
        HStack(spacing: 0) {
            KeepDesignKey(model: model)
            Color.clear
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onPull)
                .accessibilityHidden(true)
            ShareDesignKey(model: model)
        }
        .frame(height: HousingKeyStyle.height)
        .padding(.horizontal, 6)
        .frame(height: BadgeHousing.lowerEdge, alignment: .top)
    }
}

/// Keeps the design in the Library.
struct KeepDesignKey: View {
    let model: LabModel

    var body: some View {
        HousingKey(title: "KEEP", name: "Keep in My Designs", symbol: "bookmark.fill") {
            model.keep()
        }
    }
}

/// Opens the sheet with every way to share the design.
struct ShareDesignKey: View {
    let model: LabModel

    var body: some View {
        HousingKey(title: "SHARE", name: "Share", symbol: "square.and.arrow.up") {
            model.sheet = .share
        }
    }
}

/// A small key in the lower edge of the housing.
private struct HousingKey: View {
    let title: String
    let name: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                Text(title)
                    .font(Panel.text(8.5))
                    .lineLimit(1)
            }
            .foregroundStyle(Panel.label)
        }
        .buttonStyle(HousingKeyStyle())
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer {
            Label(name, systemImage: symbol)
        }
    }
}

private struct HousingKeyStyle: ButtonStyle {
    static let width: CGFloat = 66
    static let height: CGFloat = 26
    /// How far the key can be touched above and below its face.
    private static let reach: CGFloat = 9

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: Self.width, height: Self.height)
            .background(PanelKeyFace(isPressed: configuration.isPressed))
            .padding(.vertical, Self.reach)
            .contentShape(Rectangle())
            .padding(.vertical, -Self.reach)
    }
}
