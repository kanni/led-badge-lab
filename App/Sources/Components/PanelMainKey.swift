import SwiftUI

/// The lamp of `PanelMainKey`.
enum MainKeyLamp {
    case off
    case on
    /// On, and swelling slowly: something is under way.
    case pulsing
}

/// The one main key of the app, in the middle of the tab bar: a light cap that goes down under the finger,
/// with a round lamp in front of its lettering.
struct PanelMainKey: View {
    /// As the key letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
    var value = ""
    var hint = ""
    var lamp = MainKeyLamp.off
    /// How far something is, from 0 to 1. Nil shows no bar.
    var progress: Double? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                MainKeyLampView(lamp: lamp)
                Text(title)
                    .font(Panel.text(15, weight: .heavy))
                    .foregroundStyle(Panel.sendText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    // The lettering is pressed into the cap: its lower edge catches the light.
                    .shadow(color: Color.white.opacity(0.55), radius: 0, y: 1)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if let share = progress {
                    MainKeyProgress(share: share)
                }
            }
        }
        .buttonStyle(MainKeyStyle())
        .accessibilityLabel(Text(name))
        .accessibilityValue(Text(value))
        .accessibilityHint(Text(hint))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}

private struct MainKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MainKeyBody(label: configuration.label, isPressed: configuration.isPressed)
    }
}

/// The cap and the side below it. Pressed, the cap goes down until little of the side shows.
private struct MainKeyBody: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    /// The height of the side, and how much of it the cap goes down.
    private static let side: CGFloat = 4
    private static let travel: CGFloat = 3

    var body: some View {
        let down: CGFloat = isPressed ? MainKeyBody.travel : 0
        label
            .opacity(isEnabled ? 1 : 0.4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PanelKeyFace(isPressed: isPressed, isLight: true))
            .offset(y: down)
            .padding(.bottom, MainKeyBody.side)
            .background { sideFace }
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.08), value: isPressed)
            .sensoryFeedback(.impact(weight: .medium), trigger: isPressed) { _, isDown in isDown }
    }

    private var sideFace: some View {
        let shape = RoundedRectangle(cornerRadius: Panel.corner + 1, style: .continuous)
        let shades: [Color] = [Color(white: 0.5), Color(white: 0.34)]
        return shape
            .fill(LinearGradient(colors: shades, startPoint: .top, endPoint: .bottom))
            .shadow(color: Color.black.opacity(isPressed ? 0.4 : 0.7), radius: isPressed ? 1 : 4, y: isPressed ? 1 : 3)
            .padding(.top, MainKeyBody.side)
    }
}

/// A round lamp in a dark socket. Lit, it shines on the cap around it.
private struct MainKeyLampView: View {
    let lamp: MainKeyLamp
    @Environment(\.ledTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size: CGFloat = 16

    var body: some View {
        let still: Bool = lamp != .pulsing || reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
            let seconds: Double = timeline.date.timeIntervalSinceReferenceDate
            let light: Double = still ? 1 : 0.7 + 0.3 * cos(seconds * 2 * Double.pi / 1.2)
            socket(light: light)
        }
        .frame(width: MainKeyLampView.size, height: MainKeyLampView.size)
        .accessibilityHidden(true)
    }

    private func socket(light: Double) -> some View {
        ZStack {
            if lamp != .off {
                Circle()
                    .fill(tint.on)
                    .padding(-2)
                    .blur(radius: 5)
                    .opacity(light * 0.8)
            }
            // The rim: dark at the top and bright at the bottom, so that the socket looks sunk in.
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.3), Color(white: 0.95)], startPoint: .top, endPoint: .bottom))
            Circle()
                .fill(Color(white: 0.06))
                .padding(1)
            if lamp == .off {
                Circle()
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                    .padding(4)
            } else {
                Circle()
                    .fill(lens)
                    .padding(2.5)
                    .opacity(light)
            }
        }
    }

    private var lens: RadialGradient {
        let colors: [Color] = [tint.color(white: 0.75), tint.color(white: 0.1)]
        return RadialGradient(colors: colors, center: .center, startRadius: 0.5, endRadius: 6)
    }
}

/// How far it is, as a bar in the LED colour in a dark slot, so that it shows on the light key in every colour.
private struct MainKeyProgress: View {
    let share: Double
    @Environment(\.ledTint) private var tint

    var body: some View {
        let part: CGFloat = CGFloat(min(max(share, 0), 1))
        ZStack {
            Capsule()
                .fill(Color.black.opacity(0.85))
            Capsule()
                .fill(tint.on)
                .padding(1)
                .scaleEffect(x: part, y: 1, anchor: .leading)
        }
        .frame(height: 6)
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }
}
