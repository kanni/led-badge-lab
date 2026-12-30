import SwiftUI

/// Every control the app is drawn with, in its states, with sample values. Nothing here changes a design.
/// A new control is added here when it is added to `Components`.
struct ComponentGallery: View {
    @State private var choice = "b"
    @State private var isSwitchedOn = true
    @State private var lampIsOn = true
    @State private var stripKey = "wave"
    @State private var knobs: [Double] = [0.4, 3, 2]
    @State private var colour = LEDTint.yellow
    @State private var slider = 40.0
    @State private var toggle = true
    @State private var text = "Plasma"
    @State private var loadedTile = "one"
    @State private var showsSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                keyGroups
                knobGroups
                displayGroups
                gridGroups
                settingsGroups
                formGroups
                screenGroups
            }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 14)
        }
        .panelScreen("Components")
        .sheet(isPresented: $showsSheet) {
            sampleSheet
        }
    }

    private static let choices: [ChoiceOption<String>] = [
        ChoiceOption(value: "a", title: "FIRST", name: "First"),
        ChoiceOption(value: "b", title: "SECOND", name: "Second"),
        ChoiceOption(value: "c", title: "THIRD", name: "Third")
    ]

    // MARK: Keys

    @ViewBuilder
    private var keyGroups: some View {
        SettingsGroup(title: "KEYS", name: "Keys", note: Text("PanelActionKey: plain, lit, light, disabled, and with a symbol.")) {
            VStack(spacing: Panel.keySpacing) {
                HStack(spacing: Panel.keySpacing) {
                    PanelActionKey(title: "PLAIN", name: "Plain") {}
                    PanelActionKey(title: "LIT", name: "Lit", isLit: true) {}
                    PanelActionKey(title: "LIGHT", name: "Light", isLight: true) {}
                    PanelActionKey(title: "OFF", name: "Disabled") {}
                        .disabled(true)
                }
                .frame(height: 40)
                HStack(spacing: Panel.keySpacing) {
                    PanelActionKey(title: "KEEP", name: "Keep", symbol: "bookmark") {}
                    PanelActionKey(title: "", name: "Undo", symbol: "arrow.uturn.backward") {}
                        .frame(width: 44)
                    PanelShareKey(title: "SHARE", name: "Share", item: "LED Lab", preview: "LED Lab")
                }
                .frame(height: 40)
            }
        }
        SettingsGroup(title: "CHOICE KEYS", name: "Choice Keys", note: Text("ChoiceKeys: one of several, as places and, with a lamp, as switches.")) {
            VStack(spacing: Panel.keySpacing) {
                ChoiceKeys(options: ComponentGallery.choices, selected: choice) { value in
                    choice = value
                }
                .frame(height: 38)
                ChoiceKeys(options: ComponentGallery.choices, selected: choice, showsLamp: true) { value in
                    choice = value
                }
                .frame(height: 44)
            }
        }
        SettingsGroup(title: "LAMP KEYS", name: "Lamp Keys", note: Text("LampKey: a lamp, a name and the state in words. PanelLamp is the lamp alone.")) {
            HStack(spacing: Panel.keySpacing) {
                LampKey(title: "MIRROR", detail: lampIsOn ? "L-R" : "OFF", isOn: lampIsOn) {
                    lampIsOn.toggle()
                }
                LampKey(title: "OUTPUT", detail: "BANDS", isOn: true, isStepped: true) {}
                LampKey(title: "INVERT", detail: "OFF", isOn: false) {}
                    .disabled(true)
                VStack(spacing: 8) {
                    PanelLamp(isOn: true)
                    PanelLamp(isOn: false)
                }
                .frame(width: 44)
            }
            .frame(height: 48)
        }
        SettingsGroup(title: "KEY STRIP", name: "Key Strip", note: Text("KeyStrip: keys that scroll sideways, one of them lit.")) {
            KeyStrip(keys: ComponentGallery.stripKeys, current: stripKey, height: 36) { id in
                stripKey = id
            }
            .frame(height: 36)
        }
    }

    private static let stripKeys: [StripKey] = [
        StripKey(id: "spin", title: "SPIN", name: "Spin"),
        StripKey(id: "wave", title: "WAVE", name: "Wave"),
        StripKey(id: "tumble", title: "TUMBLE", name: "Tumble"),
        StripKey(id: "orbit", title: "ORBIT", name: "Orbit"),
        StripKey(id: "fly", title: "FLY THROUGH", name: "Fly Through"),
        StripKey(id: "still", title: "STILL", name: "Still")
    ]

    // MARK: Knobs

    private func reading(_ index: Int) -> KnobReading {
        var r = KnobReading()
        r.value = knobs[index]
        switch index {
        case 0:
            r.title = "ARC"
            r.text = "\(Int((knobs[0] * 100).rounded()))%"
            r.spoken = r.text
            r.low = 0
            r.high = 1
            r.step = 0.01
            r.reset = 0.5
        case 1:
            r.title = "TICKS"
            r.text = "\(Int(knobs[1]) + 1) OF 8"
            r.spoken = r.text
            r.low = 0
            r.high = 7
            r.step = 1
            r.reset = 0
            r.clicks = true
            r.tickCount = 8
            r.showsArc = false
        default:
            r.title = "CLICKS"
            r.text = "\(Int(knobs[2]))"
            r.spoken = r.text
            r.low = 1
            r.high = 5
            r.step = 1
            r.reset = 1
            r.clicks = true
            r.tickCount = 5
        }
        return r
    }

    private var knobGroups: some View {
        SettingsGroup(title: "KNOBS", name: "Knobs", note: Text("Knob: a smooth one with an arc, one with marks, and one that clicks through a few steps. A double tap puts a knob back.")) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<3, id: \.self) { index in
                    Knob(reading: reading(index), size: 52,
                         onTouch: { _ in },
                         onChange: { value in knobs[index] = value })
                }
            }
        }
    }

    // MARK: Displays

    private static let sampleDesign: Design = Presets.patterns[0].design
    private static let sampleFrame: Frame = Thumbnails.picture(of: sampleDesign)

    /// Every level of brightness, from dark at the left to full at the right.
    private static let sampleShades: Shades = {
        var shades: Shades = Shade.dark
        for x in 0..<Badge.width {
            let level: Int = min(x * 16 / Badge.width, Int(Shade.full))
            for y in 0..<Badge.height {
                shades[x * Badge.height + y] = UInt8(level)
            }
        }
        return shades
    }()

    @ViewBuilder
    private var displayGroups: some View {
        SettingsGroup(title: "BADGE", name: "Badge", note: Text("LEDMatrix: a frame of on and off, and the sixteen levels of brightness.")) {
            VStack(spacing: 8) {
                LEDMatrix(frame: ComponentGallery.sampleFrame)
                LEDMatrix(frame: nil, shades: ComponentGallery.sampleShades)
            }
        }
        SettingsGroup(title: "GLASS", name: "Glass", note: Text("ModeGlass with a ReadoutPlate, and a GlassCaption.")) {
            ModeGlass {
                ReadoutPlate(readout: Readout(title: "SIZE", value: "120%"))
                GlassCaption(text: "CAPTION")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(6)
            }
            .frame(height: 90)
        }
        SettingsGroup(title: "THUMBNAIL", name: "Thumbnail", note: Text("LEDThumbnail: a still picture on black glass.")) {
            LEDThumbnail(frame: ComponentGallery.sampleFrame)
                .frame(width: 150)
        }
    }

    // MARK: Tiles

    private static let tiles: [TileSection] = {
        let names: [String] = ["one", "two", "three"]
        var items: [TileItem] = []
        for (index, name) in names.enumerated() where index < Presets.patterns.count {
            let design: Design = Presets.patterns[index].design
            items.append(TileItem(id: name, name: Presets.patterns[index].name, art: { Composition(single: design) }))
        }
        return [TileSection(id: "sample", title: "SECTION", items: items)]
    }()

    private var gridGroups: some View {
        SettingsGroup(title: "TILE GRID", name: "Tile Grid", note: Text("TileGrid: a caption, tiles that play, and a lit border around the chosen one.")) {
            GeometryReader { proxy in
                TimelineView(.animation(minimumInterval: 0.125)) { timeline in
                    TileGrid(sections: ComponentGallery.tiles,
                             loaded: [loadedTile],
                             width: proxy.size.width,
                             time: timeline.date.timeIntervalSinceReferenceDate,
                             moves: true,
                             onTap: { tile in loadedTile = tile.id })
                }
            }
            .frame(height: 130)
            .scrollDisabled(true)
        }
    }

    // MARK: Settings

    @ViewBuilder
    private var settingsGroups: some View {
        SettingsGroup(title: "SETTINGS GROUP", name: "Settings Group", note: Text("SettingsGroup: a caption, a recessed box and a note, like every group on this screen. Inside: ColourLampRow.")) {
            ColourLampRow(selected: colour) { value in
                colour = value
            }
        }
        SettingsGroup(title: "SWITCH", name: "Switch", note: Text("PanelSwitchRow, and PanelLinkLabel on a key that opens a further screen.")) {
            VStack(spacing: 12) {
                PanelSwitchRow(title: "SAMPLE", name: "Sample", note: "One sentence about what is switched.", isOn: isSwitchedOn) { on in
                    isSwitchedOn = on
                }
                Button {} label: {
                    PanelLinkLabel(title: "FURTHER SCREEN")
                }
                .buttonStyle(PanelKeyStyle())
                .frame(height: 44)
                .accessibilityLabel(Text("Further Screen"))
            }
        }
    }

    // MARK: Forms

    @ViewBuilder
    private var formGroups: some View {
        SettingsGroup(title: "TEXT FIELD", name: "Text Field", note: Text("PanelTextField: one line to type, as a read-out.")) {
            PanelTextField(name: "Name", text: $text) {}
                .frame(height: 44)
        }
        SettingsGroup(title: "FORM", name: "Form", note: Text("A system form with panelForm(): PanelSection with a caption and a note, ValueSlider, a switch and a link.")) {
            Form {
                PanelSection("Sample", note: "The note of the section.") {
                    ValueSlider(title: "Amount", value: slider, low: 0, high: 100, step: 1, text: ValueText.percent(slider),
                                onEditing: { _ in },
                                onChange: { value in slider = value })
                    Toggle("Still Image", isOn: $toggle)
                    LabeledContent("Time", value: "40 frames")
                }
            }
            .panelForm()
            .scrollDisabled(true)
            .frame(height: 290)
        }
    }

    // MARK: Screens

    @ViewBuilder
    private var screenGroups: some View {
        SettingsGroup(title: "LINE", name: "Line", note: Text("PanelLine: between the part of a screen that stays and the part that scrolls.")) {
            PanelLine()
                .padding(.vertical, 8)
        }
        SettingsGroup(title: "SHEET", name: "Sheet", note: Text("PanelSheet: a title, a DONE key and the content. This screen itself uses panelScreen().")) {
            PanelActionKey(title: "OPEN A SHEET", name: "Open a Sheet") {
                showsSheet = true
            }
            .frame(height: 44)
        }
    }

    private var sampleSheet: some View {
        PanelSheet(title: "SAMPLE", name: "Sample", detents: [.medium]) {
            Text("The content of a sheet.")
                .font(Panel.text(12, weight: .regular))
                .foregroundStyle(Panel.dim)
                .padding(14)
        }
    }
}
