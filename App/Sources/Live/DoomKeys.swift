import SwiftUI
import UniformTypeIdentifiers

extension LiveSourceModule {
    /// The game Doom, played in the app: a strip of its picture.
    static let doom = LiveSourceModule(
        source: .doom,
        mode: AppModes.doom,
        title: "DOOM",
        name: "Doom",
        spoken: "A strip of the game's picture",
        knobs: [.liveZoom, .liveBrightness, .liveContrast, .liveLevels],
        display: { model, readout in
            AnyView(PictureDisplay(model: model, readout: readout, notes: DoomKeys.notes(model.live.doom.status)))
        },
        extraKeyCount: 1,
        extraKeys: { AnyView(GameFileKey(model: $0)) },
        lowerRow: { AnyView(DoomKeys(model: $0)) },
        // The game's keys take the room of the lamp keys and of the preset keys that a design has below them.
        lowerRowExtra: { metrics in
            metrics.spacing + metrics.presetHeight + (metrics.knobSize < 56 ? 0 : 30)
        })
}

/// The keys of the game on the Live screen: a pad to walk and turn, and keys to fire, open doors and use the menu.
/// A key is down for as long as a finger is on it, as on a keyboard.
struct DoomKeys: View {
    let model: LabModel

    var body: some View {
        let game: DoomFeed = model.live.doom
        GeometryReader { proxy in
            let side: CGFloat = min(proxy.size.height, proxy.size.width * 0.36)
            HStack(spacing: Panel.keySpacing) {
                DoomStick { held in
                    game.press(.forward, held.contains(.forward))
                    game.press(.back, held.contains(.back))
                    game.press(.left, held.contains(.left))
                    game.press(.right, held.contains(.right))
                }
                .frame(width: side)
                VStack(spacing: Panel.keySpacing) {
                    HStack(spacing: Panel.keySpacing) {
                        HoldKey(title: "MENU", name: "Menu") { game.press(.menu, $0) }
                        HoldKey(title: "OK", name: "Confirm") { game.press(.confirm, $0) }
                    }
                    HStack(spacing: Panel.keySpacing) {
                        HoldKey(title: "MAP", name: "Map") { game.press(.map, $0) }
                        HoldKey(title: "YES", name: "Yes") { game.press(.yes, $0) }
                    }
                    HStack(spacing: Panel.keySpacing) {
                        HoldKey(symbol: "arrow.left.to.line", name: "Step Left") { game.press(.stepLeft, $0) }
                        HoldKey(symbol: "arrow.right.to.line", name: "Step Right") { game.press(.stepRight, $0) }
                    }
                }
                VStack(spacing: Panel.keySpacing) {
                    HoldKey(title: "FIRE", name: "Fire", isLarge: true) { game.press(.fire, $0) }
                        .layoutPriority(1)
                    HStack(spacing: Panel.keySpacing) {
                        HoldKey(title: "OPEN", name: "Open or Use") { game.press(.use, $0) }
                        HoldKey(title: "WEAPON", name: "Next Weapon") { game.pressWeapon($0) }
                    }
                    .frame(height: max((proxy.size.height - 2 * Panel.keySpacing) / 3, 20))
                }
            }
        }
        .disabled(game.status.phase != .playing)
    }

    /// What the display says around the game's picture.
    static func notes(_ status: DoomFeed.Status) -> PictureNotes {
        let needsFile: Bool = status.phase == .needsFile
        let waiting: String = needsFile
            ? "Doom needs its game file, which is not part of LED Lab. Press FILE and choose DOOM1.WAD, DOOM.WAD, DOOM2.WAD or freedoom1.wad. You can also put the file into the LED Lab folder in the Files app."
            : "Starting Doom."
        return PictureNotes(name: "Game Picture", waiting: waiting, waitsForUser: needsFile,
                            caption: (status.started ?? status.chosen ?? "NO GAME FILE").uppercased())
    }
}

/// A key that tells when a finger comes down on it and when it leaves.
private struct HoldKey: View {
    var title = ""
    var symbol: String?
    let name: String
    var isLarge = false
    let onChange: (Bool) -> Void

    @GestureState private var isDown = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .foregroundStyle(Panel.label)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PanelKeyFace(isPressed: isDown))
            .opacity(isEnabled ? 1 : 0.38)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($isDown) { _, state, _ in
                state = true
            })
            .onChange(of: isDown) { _, down in
                onChange(down)
            }
            .onDisappear {
                onChange(false)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(name))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                tap()
            }
            .accessibilityShowsLargeContentViewer {
                Text(name)
            }
    }

    @ViewBuilder
    private var label: some View {
        if let symbol = symbol {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
        } else {
            Text(title)
                .font(Panel.text(isLarge ? 15 : 10.5, weight: isLarge ? .heavy : .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
        }
    }

    /// For VoiceOver, which has no finger to hold down: a short press.
    private func tap() {
        onChange(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            onChange(false)
        }
    }
}

/// The pad to walk and turn: where the finger lies from the middle says where to go.
/// Up and down walk, left and right turn, and the corners do both.
private struct DoomStick: View {
    enum Way: CaseIterable {
        case forward, back, left, right
    }

    let onChange: (Set<Way>) -> Void

    /// Where the finger is from the middle of the pad, in points. Nil without a finger.
    @GestureState private var pull: CGSize? = nil
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.ledTint) private var tint

    var body: some View {
        GeometryReader { proxy in
            let size: CGSize = proxy.size
            let radius: CGFloat = min(size.width, size.height) / 2
            ZStack {
                Circle()
                    .fill(Panel.well)
                Circle()
                    .strokeBorder(Panel.keyEdge, lineWidth: 1)
                arrows(radius: radius)
                Circle()
                    .fill(pull == nil ? Panel.key : Panel.lit(tint))
                    .overlay { Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1) }
                    .frame(width: radius * 0.7, height: radius * 0.7)
                    .offset(DoomStick.knob(pull, radius: radius))
            }
            .frame(width: radius * 2, height: radius * 2)
            .frame(width: size.width, height: size.height)
            .opacity(isEnabled ? 1 : 0.38)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($pull) { value, state, _ in
                state = CGSize(width: value.location.x - size.width / 2, height: value.location.y - size.height / 2)
            })
            .onChange(of: pull) { _, now in
                onChange(DoomStick.ways(now, radius: radius))
            }
        }
        .onDisappear {
            onChange([])
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Walk and Turn"))
        .accessibilityActions {
            Button("Walk Forward") { nudge(.forward) }
            Button("Walk Back") { nudge(.back) }
            Button("Turn Left") { nudge(.left) }
            Button("Turn Right") { nudge(.right) }
        }
    }

    private func arrows(radius: CGFloat) -> some View {
        let reach: CGFloat = radius * 0.72
        return ZStack {
            Image(systemName: "arrowtriangle.up.fill").offset(y: -reach)
            Image(systemName: "arrowtriangle.down.fill").offset(y: reach)
            Image(systemName: "arrowtriangle.left.fill").offset(x: -reach)
            Image(systemName: "arrowtriangle.right.fill").offset(x: reach)
        }
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(Panel.dim)
        .accessibilityHidden(true)
    }

    /// Where the knob is drawn: under the finger, as far as the pad reaches.
    private static func knob(_ pull: CGSize?, radius: CGFloat) -> CGSize {
        guard let pull = pull else { return .zero }
        let length: CGFloat = max((pull.width * pull.width + pull.height * pull.height).squareRoot(), 0.001)
        let scale: CGFloat = min(length, radius * 0.62) / length
        return CGSize(width: pull.width * scale, height: pull.height * scale)
    }

    /// The ways a finger asks for. Near the middle it asks for nothing.
    private static func ways(_ pull: CGSize?, radius: CGFloat) -> Set<Way> {
        guard let pull = pull else { return [] }
        let rest: CGFloat = radius * 0.24
        var out = Set<Way>()
        if pull.height < -rest { out.insert(.forward) }
        if pull.height > rest { out.insert(.back) }
        if pull.width < -rest { out.insert(.left) }
        if pull.width > rest { out.insert(.right) }
        return out
    }

    /// For VoiceOver: a short step one way.
    private func nudge(_ way: Way) {
        onChange([way])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            onChange([])
        }
    }
}

/// The FILE key: which game file to play, and a way to bring one into the app.
struct GameFileKey: View {
    let model: LabModel
    @State private var isImporting = false
    @State private var problem: String?

    var body: some View {
        let feed: DoomFeed = model.live.doom
        let game: DoomFeed.Status = feed.status
        Menu {
            Section {
                ForEach(game.files, id: \.self) { name in
                    Button {
                        if let note = feed.choose(name) { problem = note }
                    } label: {
                        if name == (game.started ?? game.chosen) {
                            Label(name, systemImage: "checkmark")
                        } else {
                            Text(name)
                        }
                    }
                }
            }
            Section {
                Button {
                    isImporting = true
                } label: {
                    Label("Choose a Game File…", systemImage: "folder")
                }
            }
        } label: {
            Text("FILE")
                .font(Panel.text(10.5))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PanelKeyFace())
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Game File"))
        .accessibilityValue(Text(game.started ?? game.chosen ?? "None"))
        .accessibilityShowsLargeContentViewer {
            Text("Game File")
        }
        .onAppear {
            feed.refresh()
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.data]) { result in
            guard case .success(let url) = result else { return }
            if let note = feed.add(from: url) { problem = note }
        }
        .alert("Doom", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }
}
