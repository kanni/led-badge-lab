import Foundation
import Observation

/// The screens that open from the main screen.
enum Route: Hashable {
    /// The details of the layer being edited, whatever its kind.
    case adjust
    /// One function of a pattern, by its place.
    case function(Int)
    case output
    case scope
    case space
    case time
    case reference
    case angle
    case movement
    case look
}

/// The sheets that open over the Create tab.
enum SheetKind: String, Identifiable {
    /// All shapes, for the 3D layer being edited.
    case shapes
    /// All fonts, for the text layer being edited.
    case fonts
    /// Keeping, sharing and copying what the badge would show.
    case share

    var id: String { rawValue }
}

/// The app's state: what is being made, its frames, the kept designs, and playback.
///
/// What is being made is a `Composition`: one to four layers, each a `Design`. The controls of the
/// Create tab always work on one of them, the selected layer, which is what `design` gives.
@Observable
final class LabModel {
    // MARK: The design

    /// Everything the badge would show: the layers, back to front.
    private(set) var art: Composition
    /// The layer the controls work on.
    private(set) var selectedLayer = 0
    /// The layer being edited.
    var design: Design { art[selectedLayer] }
    /// The frames of `rendered`, which follows `art` a moment later.
    private(set) var frames: [Frame] = []
    /// The levels of brightness of `frames`, if the design has them on the badge in use.
    private(set) var shades: [Shades]?
    private(set) var info = PreviewInfo()
    /// The share of lit LEDs of the layer being edited on its own, in percent.
    private(set) var layerLitPercent = 0
    private(set) var kept: [KeptDesign] = []

    private(set) var careful = false
    private(set) var hasSent = false
    private(set) var hasTurned = false
    /// The colour the LEDs are drawn in.
    private(set) var ledTint = LEDTint.yellow
    /// The firmware of the user's badge: what the app may make and how it sends.
    private(set) var firmware = Firmware.original
    /// The modes the user switched off in Settings, by the ids in `AppModes`.
    private(set) var disabledModes: Set<String> = []

    // MARK: Screen state

    /// The tab that shows. Changed with `show`.
    private(set) var tab = AppTab.create
    /// True while the Live tab shows: the badge follows the phone then, in place of a design.
    var isLive: Bool { tab == .live }
    /// The screens pushed on the Create tab.
    var path: [Route] = []
    var sheet: SheetKind?
    /// Whether the user opened or closed the layer drawer. Nil until then. Not saved.
    private var drawerChoice: Bool?
    /// The drawer behind the badge with the layers. Until the user decides, it is open when there is more than one.
    var isDrawerOpen: Bool { drawerChoice ?? !art.isSingle }
    /// True while the drawer shows the kinds of layer to add.
    var isAddingLayer = false
    /// The list the Library tab shows.
    var libraryTab = BrowserTab.pattern
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// True while a random design is being looked for.
    private(set) var isThinking = false
    /// A short confirmation, such as "Kept".
    private(set) var notice = ""
    private(set) var noticeCount = 0
    /// True if the notice says why something can not be done.
    private(set) var noticeIsRefusal = false

    // MARK: Playback

    private(set) var isPlaying = true
    private(set) var isTurning = false
    private var loopStart = Date()
    private var heldPhase = 0.0

    let send = SendController()
    let live = LiveController()

    /// What `wholeFrames` belong to. The preview may be ahead of it with a draft.
    @ObservationIgnored private var rendered: Composition
    @ObservationIgnored private var renderedFirmware = Firmware.original
    @ObservationIgnored private var wholeFrames: [Frame] = []
    @ObservationIgnored private var wholeShades: [Shades]?
    /// What the last connection found the badge to run.
    @ObservationIgnored private var foundFirmware: Firmware?
    @ObservationIgnored private let store: Store
    @ObservationIgnored private let worker = FrameWorker()
    @ObservationIgnored private var saveTask: DispatchWorkItem?
    @ObservationIgnored private var migration: WebMigration?
    @ObservationIgnored private var hasEdited = false
    @ObservationIgnored private var undoObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var ownUndoManager = UndoManager()
    @ObservationIgnored private weak var givenUndoManager: UndoManager?

    // Edits to one control within a short time, or within one drag, count as one step for Undo.
    @ObservationIgnored private var lastEditKey: String?
    @ObservationIgnored private var lastEditTime = Date.distantPast
    @ObservationIgnored private var gestureKey: String?

    // The Amount slider asks for many levels of one pattern, so the samples are kept.
    @ObservationIgnored private var sampleLayers: [Layer] = []
    @ObservationIgnored private var sampleSettings = PatternSettings()
    @ObservationIgnored private var samples: PatternRender.Samples?

    // Turning a 3D shape by dragging.
    @ObservationIgnored private var turnStart: (rx: Double, ry: Double, fits: Bool)?

    init(store: Store = Store(), state: AppState? = nil, migrates: Bool = true) {
        self.store = store
        var loaded = state
        var foundFile = state != nil
        if loaded == nil, case .state(let saved) = store.load() {
            loaded = saved
            foundFile = true
        }
        let start = loaded ?? AppState()
        var first = start.art
        selectedLayer = first.normalize(selected: start.selected)
        art = first
        rendered = first
        kept = start.kept
        disabledModes = start.disabledModes
        careful = start.careful
        hasSent = start.hasSent
        hasTurned = start.hasTurned
        ledTint = start.ledTint
        firmware = start.firmware
        Badge.firmware = start.firmware
        live.send = send
        live.follow(disabled: start.disabledModes)
        live.onQuitGame = { [weak self] in
            self?.show(.create)
        }
        // A long animation is drawn in the background, like every change after this one.
        let isLong: Bool = RenderResult.isLong(first)
        if let result = RenderResult.make(first, selected: selectedLayer, draft: isLong) {
            take(result)
        }
        if isLong { render() }
        send.onSuccess = { [weak self] in
            guard let self = self else { return }
            if !self.hasSent {
                self.hasSent = true
                self.scheduleSave()
            }
            self.followBadge()
        }
        send.onFirmware = { [weak self] found in
            self?.foundFirmware = found
        }
        send.onFailure = { [weak self] code in
            if code == "original" { self?.followBadge(quietly: true) }
        }
        if migrates && WebMigration.isNeeded {
            startMigration(replaceDesign: !foundFile)
        }
    }

    // MARK: Undo

    var undoManager: UndoManager { givenUndoManager ?? ownUndoManager }

    /// The window's undo manager, so that shaking and the three finger gestures undo as well.
    func use(_ manager: UndoManager?) {
        guard manager !== givenUndoManager else { return }
        givenUndoManager = manager
        for observer in undoObservers { NotificationCenter.default.removeObserver(observer) }
        undoObservers = []
        let names: [Notification.Name] = [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange,
                                           .NSUndoManagerDidCloseUndoGroup, .NSUndoManagerCheckpoint]
        for name in names {
            undoObservers.append(NotificationCenter.default.addObserver(forName: name, object: undoManager, queue: .main) { [weak self] _ in
                self?.refreshUndo()
            })
        }
        refreshUndo()
    }

    private func refreshUndo() {
        let undo = undoManager.canUndo, redo = undoManager.canRedo
        if undo != canUndo { canUndo = undo }
        if redo != canRedo { canRedo = redo }
    }

    func undo() {
        guard undoManager.canUndo else { return }
        undoManager.undo()
        refreshUndo()
    }

    func redo() {
        guard undoManager.canRedo else { return }
        undoManager.redo()
        refreshUndo()
    }

    private func registerUndo(to old: Composition, selected: Int, named name: String) {
        let manager = undoManager
        manager.registerUndo(withTarget: self) { model in
            let current = model.art
            let layer = model.selectedLayer
            model.registerUndo(to: current, selected: layer, named: name)
            model.lastEditKey = nil
            model.apply(old, selected: selected)
        }
        manager.setActionName(name)
    }

    // MARK: Editing

    /// Changes the layer being edited. Edits with the same `key` that follow each other closely are undone together.
    func edit(_ key: String? = nil, named name: String = "Change", _ change: (inout Design) -> Void) {
        var layer = design
        let speed = layer.speed
        change(&layer)
        var next = art
        next[selectedLayer] = layer
        // The layers play in one loop, so they share one speed.
        if layer.speed != speed { next.setSpeed(layer.speed) }
        commit(next, selected: selectedLayer, key: key, named: name)
    }

    /// Changes the stack of layers, and which of them is selected.
    func editArt(_ key: String? = nil, named name: String = "Change", _ change: (inout Composition, inout Int) -> Void) {
        var next = art
        var selected = selectedLayer
        change(&next, &selected)
        commit(next, selected: selected, key: key, named: name)
    }

    private func commit(_ wanted: Composition, selected: Int, key: String?, named name: String) {
        var next = wanted
        // A 3D shape that brings a pattern behind it gets that pattern as a layer of its own.
        let index = next.normalize(selected: selected)
        guard next != art else {
            select(index)
            return
        }
        let now = Date()
        let joins = key != nil && key == lastEditKey && (gestureKey == key || now.timeIntervalSince(lastEditTime) < 1)
        if !joins { registerUndo(to: art, selected: selectedLayer, named: name) }
        lastEditKey = key
        lastEditTime = now
        hasEdited = true
        apply(next, selected: index)
        refreshUndo()
    }

    /// Sliders call this when a drag starts and ends, so that one drag is one step for Undo.
    func gesture(_ key: String, active: Bool) {
        gestureKey = active ? key : nil
        if !active { lastEditTime = .distantPast }
    }

    private func apply(_ next: Composition, selected: Int) {
        let lengthChanged = next.frameCount != art.frameCount || next.speed != art.speed
            || next.layers.map(\.kind) != art.layers.map(\.kind)
        let phase = lengthChanged ? self.phase(at: Date()) : 0
        art = next
        select(selected)
        if lengthChanged {
            // Keep the place in the loop when its length changes.
            heldPhase = phase
            loopStart = Date().addingTimeInterval(-phase * loopLength)
        }
        send.clear()
        render()
        scheduleSave()
    }

    private func render() {
        let target = art
        worker.render(target, selected: selectedLayer) { [weak self] result in
            self?.take(result)
        }
    }

    private func take(_ result: RenderResult) {
        frames = result.frames
        shades = result.shades
        if !result.isDraft {
            rendered = result.art
            renderedFirmware = result.firmware
            wholeFrames = result.frames
            wholeShades = result.shades
        }
        if info != result.info { info = result.info }
        if layerLitPercent != result.layerPercent { layerLitPercent = result.layerPercent }
    }

    // MARK: Presets, shapes and random designs

    /// Loads a preset into the layer being edited. The other layers stay.
    func choose(_ preset: Preset) {
        edit(named: "Choose Preset") { layer in
            let text = layer.x.text
            layer = layer.mixed(with: preset.design)
            // Text presets are styles, so the text stays.
            if layer.isText { layer.x.text = text }
        }
    }

    /// Makes the layer being edited a pattern, a 3D shape or a text.
    func setKind(_ kind: DesignKind) {
        edit(named: "Change Kind of Layer") { $0.kind = kind }
    }

    // MARK: Layers

    var canAddLayer: Bool { art.canAdd }

    /// Chooses the layer the controls work on. Not a step for Undo.
    func selectLayer(_ index: Int) {
        guard index != selectedLayer, art.layers.indices.contains(index) else { return }
        select(index)
        render()
        lastEditKey = nil
        // The screens that are open belong to the layer before.
        if !path.isEmpty { path = [] }
        scheduleSave()
    }

    private func select(_ index: Int) {
        let next = min(max(index, 0), art.layers.count - 1)
        if next != selectedLayer { selectedLayer = next }
    }

    /// Puts a new layer in front of the one being edited, and selects it.
    func addLayer(_ kind: DesignKind) {
        guard art.canAdd else { return }
        editArt(named: "Add Layer") { art, selected in
            var layer = Composition.starter(kind)
            layer.speed = art.speed
            if let index = art.insert(layer, above: selected) { selected = index }
        }
    }

    func duplicateLayer(_ index: Int) {
        guard art.canAdd else { return }
        editArt(named: "Duplicate Layer") { art, selected in
            if let copy = art.duplicate(at: index) { selected = copy }
        }
    }

    /// Takes a layer away. The last one stays.
    func removeLayer(_ index: Int) {
        guard art.layers.count > 1, art.layers.indices.contains(index) else { return }
        editArt(named: "Delete Layer") { art, selected in
            art.remove(at: index)
            if selected > index || selected >= art.layers.count { selected = max(selected - 1, 0) }
        }
    }

    /// Moves a layer towards the front, or towards the back if `offset` is negative. The same layer stays selected.
    func moveLayer(_ index: Int, by offset: Int) {
        let target = index + offset
        guard art.layers.indices.contains(index), art.layers.indices.contains(target) else { return }
        editArt(named: "Move Layer") { art, selected in
            art.move(from: index, by: offset)
            if selected == index {
                selected = target
            } else if selected > index && selected <= target {
                selected -= 1
            } else if selected < index && selected >= target {
                selected += 1
            }
        }
    }

    func setLayerHidden(_ index: Int, _ hidden: Bool) {
        guard art.layers.indices.contains(index) else { return }
        editArt(named: hidden ? "Hide Layer" : "Show Layer") { art, _ in
            art[index].mix.hidden = hidden
        }
    }

    /// How a layer meets the layers behind it.
    func setBlend(_ blend: LayerBlend, ofLayer index: Int) {
        guard art.layers.indices.contains(index) else { return }
        editArt(named: "Change Blend") { art, _ in
            art[index].mix.blend = blend
        }
    }

    /// Half as bright, for a badge with levels of brightness.
    func setDim(_ dim: Bool, ofLayer index: Int) {
        guard art.layers.indices.contains(index) else { return }
        editArt(named: "Change Brightness") { art, _ in
            art[index].mix.dim = dim
        }
    }

    func setDrawer(open: Bool) {
        drawerChoice = open
        if !open { isAddingLayer = false }
    }

    // MARK: Tabs and modes

    /// Shows a tab. Live starts when its tab opens and stops when it is left.
    func show(_ next: AppTab) {
        guard next != tab else { return }
        if next == .live {
            guard firmware == .lean, isEnabled(AppModes.live), !send.isSending else { return }
        }
        let wasLive = isLive
        tab = next
        if wasLive { live.stop() }
        if next == .live {
            send.clear()
            live.start()
        }
    }

    /// Shows the Library tab, on the list of one kind.
    func showLibrary(_ list: BrowserTab? = nil) {
        libraryTab = list ?? BrowserTab(kind: design.kind)
        show(.library)
    }

    func isEnabled(_ mode: String) -> Bool {
        !disabledModes.contains(mode)
    }

    /// Switches a mode on or off. A mode that is off does not show anywhere in the app.
    func setMode(_ mode: String, enabled: Bool) {
        guard enabled != isEnabled(mode) else { return }
        if enabled {
            disabledModes.remove(mode)
        } else {
            disabledModes.insert(mode)
            if mode == AppModes.live && isLive { show(.create) }
        }
        live.follow(disabled: disabledModes)
        scheduleSave()
    }

    // MARK: The badge

    /// What the app makes follows the firmware: the original takes 40 frames of on and off, the lean one
    /// long animations, levels of brightness and live frames.
    func setFirmware(_ value: Firmware) {
        guard value != firmware else { return }
        if value == .original && isLive { show(.create) }
        firmware = value
        Badge.firmware = value
        samples = nil
        render()
        scheduleSave()
    }

    /// Takes over what the last connection found, so that nobody has to know which firmware a badge runs.
    private func followBadge(quietly: Bool = false) {
        guard let found = foundFirmware, found != firmware else { return }
        foundFirmware = nil
        setFirmware(found)
        if quietly { return }
        say(found == .lean ? "Custom firmware found. Long animations, shades and Live are on."
            : "This badge has the original firmware. The app now makes animations for it.")
    }

    /// Shades in place of on and off, for a pattern or the pattern behind a 3D shape.
    func setShades(_ on: Bool) {
        edit(named: "Change Shades") { $0.wantsShades = on }
    }

    func setText(_ text: String) {
        edit("x.text", named: "Change Text") {
            $0.x.text = TextSettings.tidy(text)
            $0.x.n = ""
        }
    }

    func setFont(_ key: String) {
        edit(named: "Choose Font") { $0.x.font = key }
    }

    func setShape(_ key: String) {
        edit(named: "Choose Shape") { Editing.setShape(&$0.o, key) }
    }

    func setMotion(_ key: String) {
        edit(named: "Choose Motion") { Editing.setMotion(&$0.o, key) }
    }

    func surprise() {
        think(named: "Random Design") { Randomizer().surprise($0) }
    }

    func vary() {
        think(named: "Small Random Change") { Randomizer().vary($0) }
    }

    private func think(named name: String, _ work: @escaping (Design) -> Design) {
        guard !isThinking else { return }
        isThinking = true
        let start = design
        let whole = art
        DispatchQueue.global(qos: .userInitiated).async {
            let result = work(start)
            DispatchQueue.main.async {
                self.isThinking = false
                if self.art == whole { self.edit(named: name) { $0 = result } }
            }
        }
    }

    // MARK: Amount

    /// The share of lit LEDs in percent, as the Amount slider shows it.
    var amount: Double {
        Double(min(max(layerLitPercent, 2), 70))
    }

    func setAmount(_ percent: Double) {
        var g = design.g
        g.amountValue = 0
        g.n = ""
        if samples == nil || sampleLayers != design.ls || sampleSettings != g {
            sampleLayers = design.ls
            sampleSettings = g
            samples = PatternRender.samples(layers: design.ls, settings: design.g)
        }
        guard let samples = samples else { return }
        let value = PatternRender.tuned(samples, settings: design.g, want: percent / 100)
        edit("amount", named: "Change Amount") { $0.g.amountValue = value }
    }

    // MARK: Turning a 3D shape

    func beginTurn() {
        guard design.isSolid, turnStart == nil else { return }
        let o = design.o
        turnStart = (o.rx, o.ry, abs(o.size - SolidRender.fit(o)) < 0.02)
        heldPhase = phase(at: Date())
        isTurning = true
        gesture("turn", active: true)
    }

    func turn(dx: Double, dy: Double) {
        guard let start = turnStart else { return }
        edit("turn", named: "Turn Shape") { Editing.turn(&$0.o, fromTilt: start.rx, turn: start.ry, dx: dx, dy: dy) }
        if !hasTurned {
            hasTurned = true
            scheduleSave()
        }
    }

    func endTurn() {
        guard let start = turnStart else { return }
        turnStart = nil
        let o = design.o
        if (o.rx != start.rx || o.ry != start.ry) && start.fits && o.go != 4 {
            edit("turn", named: "Turn Shape") { $0.o.size = SolidRender.fit($0.o) }
        }
        gesture("turn", active: false)
        isTurning = false
        loopStart = Date().addingTimeInterval(-heldPhase * loopLength)
    }

    /// For VoiceOver and the keyboard: turn by a fixed step.
    func nudge(tilt: Double, turn: Double) {
        edit("nudge", named: "Turn Shape") {
            $0.o.rx = JS.clamp($0.o.rx + tilt, -90, 90)
            $0.o.ry = Editing.wrapAngle($0.o.ry + turn)
        }
    }

    // MARK: Playback

    func setPlaying(_ plays: Bool) {
        guard plays != isPlaying else { return }
        if plays {
            loopStart = Date().addingTimeInterval(-heldPhase * loopLength)
        } else {
            heldPhase = phase(at: Date())
        }
        isPlaying = plays
    }

    /// Careful mode leaves a pause after each packet, for badges that garble fast uploads.
    func setCareful(_ value: Bool) {
        guard value != careful else { return }
        careful = value
        scheduleSave()
    }

    func setLEDTint(_ value: LEDTint) {
        guard value != ledTint else { return }
        ledTint = value
        scheduleSave()
    }

    /// Seconds for one loop at the badge's own speed.
    var loopLength: Double { max(art.loopSeconds, 0.05) }

    /// Seconds between two frames on the badge.
    var frameInterval: Double { 1 / Badge.framesPerSecond[min(max(art.speed, 1), 8) - 1] }

    var isAnimating: Bool { isPlaying && !isTurning && !art.isStill }

    /// The place in the whole loop, 0 to 1.
    func phase(at date: Date) -> Double {
        if art.isStill { return 0 }
        guard isPlaying && !isTurning else { return heldPhase }
        let length = loopLength
        let elapsed = date.timeIntervalSince(loopStart).truncatingRemainder(dividingBy: length)
        return (elapsed < 0 ? elapsed + length : elapsed) / length
    }

    /// The place in `frames` that the badge would show at this moment. A draft has fewer frames than the
    /// design, spread over the same loop.
    private func index(at date: Date) -> Int {
        let index = Int((phase(at: date) * Double(frames.count) + 1e-6).rounded(.down))
        return min(max(index, 0), frames.count - 1)
    }

    /// The frame the badge would show at this moment.
    func frame(at date: Date) -> Frame? {
        guard !frames.isEmpty else { return nil }
        return frames[index(at: date)]
    }

    /// Its levels of brightness, if the design has them.
    func shades(at date: Date) -> Shades? {
        guard let shades = shades, shades.count == frames.count, !frames.isEmpty else { return nil }
        return shades[index(at: date)]
    }

    /// The moment of its own loop, 0 to 1, that the layer being edited is at: what the scope and the turning pad draw.
    func moment(at date: Date) -> Double {
        design.isStill ? design.moment : art.phase(ofLayer: selectedLayer, at: phase(at: date))
    }

    // MARK: Kept designs

    func say(_ text: String, isRefusal: Bool = false) {
        notice = text
        noticeIsRefusal = isRefusal
        noticeCount += 1
        let shown = noticeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.noticeCount == shown { self?.notice = "" }
        }
    }

    /// Keeps everything that shows, with all its layers.
    func keep() {
        var copy = art
        if copy.name.isEmpty { copy.name = "Design \(kept.count + 1)" }
        kept.insert(KeptDesign(art: copy), at: 0)
        if kept.count > AppState.maxKept { kept.removeLast(kept.count - AppState.maxKept) }
        scheduleSave()
        say("Kept in My Designs")
    }

    /// Opens a kept design in place of everything that shows.
    func open(_ item: KeptDesign) {
        commit(item.art, selected: item.art.layers.count - 1, key: nil, named: "Open Design")
    }

    func rename(_ id: UUID, to name: String) {
        guard let index = kept.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        kept[index].name = trimmed
        scheduleSave()
    }

    func removeKept(_ ids: [UUID]) {
        kept.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    func moveKept(from source: IndexSet, to destination: Int) {
        // The same as Array.move(fromOffsets:toOffset:), without needing SwiftUI here.
        let moving = source.sorted().map { kept[$0] }
        let before = source.filter { $0 < destination }.count
        var rest = kept
        for index in source.sorted(by: >) { rest.remove(at: index) }
        rest.insert(contentsOf: moving, at: destination - before)
        kept = rest
        scheduleSave()
    }

    /// Adds a design from a file to the kept designs. Returns false if the file holds something else.
    func importDesign(from data: Data, fileName: String) -> Bool {
        guard var found = DesignFile.composition(from: data) else { return false }
        if found.name.isEmpty { found.name = DesignCleaner.word(fileName) }
        kept.insert(KeptDesign(art: found), at: 0)
        if kept.count > AppState.maxKept { kept.removeLast(kept.count - AppState.maxKept) }
        scheduleSave()
        return true
    }

    // MARK: Output

    /// What shows now, with frames that belong to it. Computes them now if the preview is still behind.
    private func current() -> (art: Composition, frames: [Frame], shades: [Shades]?) {
        if rendered == art && renderedFirmware == firmware && !wholeFrames.isEmpty {
            return (art, wholeFrames, wholeShades)
        }
        let film = CompositionRenderer(art).film()
        return (art, film?.frames ?? [], film?.shades)
    }

    var exportName: String {
        art.name.isEmpty ? "Function" : art.name
    }

    func badgeMagicJSON() -> String {
        let now = current()
        return Export.badgeMagicJSON(Export.messages(for: now.art, frames: now.frames))
    }

    /// For the share menu: made from the frames on screen, so that building the menu never has to wait.
    var sharedBadgeMagicJSON: String {
        Export.badgeMagicJSON(Export.messages(for: rendered, frames: wholeFrames))
    }

    func editorCode() -> String {
        let now = current()
        return Export.editorCode(for: now.art, frames: now.frames)
    }

    func sendToBadge() {
        guard !send.isSending, !send.wantsLive else { return }
        let now = current()
        foundFirmware = nil
        do {
            // For the lean firmware: the animation as it stores it. A scrolling text that is too long
            // for that goes the old way, which the lean firmware takes as well.
            var container: [UInt8]?
            if firmware == .lean {
                container = try Export.container(for: now.art, frames: now.frames, shades: now.shades)
            }
            // The data for the original firmware goes along whenever it can hold the design, so that the
            // same tap works on a badge that turns out to have it.
            var legacy: [UInt8]?
            if container == nil {
                legacy = try Export.encode(Export.messages(for: now.art, frames: now.frames))
            } else if now.shades == nil {
                legacy = try? Export.encode(Export.messages(for: now.art, frames: now.frames))
            }
            send.send(legacy: legacy, container: container, careful: careful)
        } catch let error as ExportError {
            send.fail(error.message)
        } catch {
            send.fail("The badge data is not valid, so nothing was sent.")
        }
    }

    // MARK: Saving

    private var state: AppState {
        AppState(art: art, selected: selectedLayer, kept: kept, careful: careful, hasSent: hasSent, hasTurned: hasTurned,
                 ledTint: ledTint, firmware: firmware, disabledModes: disabledModes)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: task)
    }

    /// Writes any change that is still waiting. Called when the app leaves the screen.
    func saveNow() {
        guard saveTask != nil else { return }
        saveTask?.cancel()
        saveTask = nil
        try? store.save(state)
    }

    // MARK: Taking over the designs of version 2

    private func startMigration(replaceDesign: Bool) {
        let migration = WebMigration()
        self.migration = migration
        migration.run { [weak self] old in
            guard let self = self else { return }
            self.migration = nil
            guard let old = old else { return }
            for item in old.kept.reversed() where !self.kept.contains(where: { $0.art == item.art }) {
                self.kept.insert(item, at: 0)
            }
            if self.kept.count > AppState.maxKept { self.kept.removeLast(self.kept.count - AppState.maxKept) }
            if replaceDesign && !self.hasEdited {
                var taken = old.art
                self.selectedLayer = taken.normalize(selected: old.selected)
                self.art = taken
                self.careful = old.careful
                self.hasSent = old.hasSent
                self.hasTurned = old.hasTurned
                self.render()
            }
            self.scheduleSave()
            self.saveNow()
        }
    }
}
