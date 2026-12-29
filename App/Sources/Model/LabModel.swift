import Foundation
import Observation

/// The screens that open from the main screen.
enum Route: Hashable {
    case adjust
    case advanced
    case layer(Int)
    case output
    case scope
    case space
    case time
    case reference
    case angle
    case movement
    case look
    case background
}

enum SheetKind: String, Identifiable {
    case presets
    case shapes
    case fonts
    case designs
    case settings

    var id: String { rawValue }
}

/// The app's state: the design being edited, its frames, the kept designs, and playback.
@Observable
final class LabModel {
    // MARK: The design

    private(set) var design: Design
    /// The frames of `rendered`, which follows `design` a moment later.
    private(set) var frames: [Frame] = []
    /// The levels of brightness of `frames`, if the design has them on the badge in use.
    private(set) var shades: [Shades]?
    private(set) var info = PreviewInfo()
    private(set) var kept: [KeptDesign] = []

    private(set) var careful = false
    private(set) var hasSent = false
    private(set) var hasTurned = false
    /// The colour the LEDs are drawn in.
    private(set) var ledTint = LEDTint.yellow
    /// The firmware of the user's badge: what the app may make and how it sends.
    private(set) var firmware = Firmware.original
    /// True while the Live screen shows in place of a design.
    private(set) var isLive = false

    // MARK: Screen state

    var path: [Route] = []
    var sheet: SheetKind?
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// True while a random design is being looked for.
    private(set) var isThinking = false
    /// A short confirmation, such as "Kept".
    private(set) var notice = ""
    private(set) var noticeCount = 0

    // MARK: Playback

    private(set) var isPlaying = true
    private(set) var isTurning = false
    private var loopStart = Date()
    private var heldPhase = 0.0

    let send = SendController()
    let live = LiveController()
    let thumbnails = Thumbnails()

    /// The design that `wholeFrames` belong to. The preview may be ahead of it with a draft.
    @ObservationIgnored private var rendered: Design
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
        design = start.design
        rendered = start.design
        kept = start.kept
        careful = start.careful
        hasSent = start.hasSent
        hasTurned = start.hasTurned
        ledTint = start.ledTint
        firmware = start.firmware
        Badge.firmware = start.firmware
        live.send = send
        live.onQuitGame = { [weak self] in
            self?.setLive(false)
        }
        // A long animation is drawn in the background, like every change after this one.
        let isLong: Bool = !start.design.isText && !start.design.isStill && start.design.frameCount > 2 * RenderResult.draftFrames
        if let first = RenderResult.make(start.design, draft: isLong) {
            take(first)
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

    private func registerUndo(to old: Design, named name: String) {
        let manager = undoManager
        manager.registerUndo(withTarget: self) { model in
            let current = model.design
            model.registerUndo(to: current, named: name)
            model.lastEditKey = nil
            model.apply(old)
        }
        manager.setActionName(name)
    }

    // MARK: Editing

    /// Changes the design. Edits with the same `key` that follow each other closely are undone together.
    func edit(_ key: String? = nil, named name: String = "Change", _ change: (inout Design) -> Void) {
        var next = design
        change(&next)
        commit(next, key: key, named: name)
    }

    private func commit(_ next: Design, key: String?, named name: String) {
        guard next != design else { return }
        let now = Date()
        let joins = key != nil && key == lastEditKey && (gestureKey == key || now.timeIntervalSince(lastEditTime) < 1)
        if !joins { registerUndo(to: design, named: name) }
        lastEditKey = key
        lastEditTime = now
        hasEdited = true
        apply(next)
        refreshUndo()
    }

    /// Sliders call this when a drag starts and ends, so that one drag is one step for Undo.
    func gesture(_ key: String, active: Bool) {
        gestureKey = active ? key : nil
        if !active { lastEditTime = .distantPast }
    }

    private func apply(_ next: Design) {
        let lengthChanged = next.frameCount != design.frameCount || next.speed != design.speed || next.kind != design.kind
        let phase = lengthChanged ? self.phase(at: Date()) : 0
        design = next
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
        let target = design
        worker.render(target) { [weak self] result in
            self?.take(result)
        }
    }

    private func take(_ result: RenderResult) {
        frames = result.frames
        shades = result.shades
        if !result.isDraft {
            rendered = result.design
            renderedFirmware = result.firmware
            wholeFrames = result.frames
            wholeShades = result.shades
        }
        if info != result.info { info = result.info }
    }

    // MARK: Presets, shapes and random designs

    var selectedPreset: Preset? { Presets.matching(design) }

    func choose(_ preset: Preset) {
        var next = design.mixed(with: preset.design)
        // Text presets are styles, so the text stays.
        if next.isText { next.x.text = design.x.text }
        commit(next, key: nil, named: "Choose Preset")
    }

    func setKind(_ kind: DesignKind) {
        if isLive { setLive(false) }
        edit(named: "Switch Mode") { $0.kind = kind }
    }

    // MARK: The badge

    /// What the app makes follows the firmware: the original takes 40 frames of on and off, the lean one
    /// long animations, levels of brightness and live frames.
    func setFirmware(_ value: Firmware) {
        guard value != firmware else { return }
        if value == .original && isLive { setLive(false) }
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

    /// Opens or leaves the Live screen, where the badge shows what the camera sees.
    func setLive(_ on: Bool) {
        guard on != isLive, !on || firmware == .lean else { return }
        if on {
            guard !send.isSending else { return }
            isLive = true
            if !path.isEmpty { path = [] }
            send.clear()
            live.start()
        } else {
            isLive = false
            live.stop()
        }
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
        DispatchQueue.global(qos: .userInitiated).async {
            let result = work(start)
            DispatchQueue.main.async {
                self.isThinking = false
                if self.design == start { self.commit(result, key: nil, named: name) }
            }
        }
    }

    // MARK: Amount

    /// The share of lit LEDs in percent, as the Amount slider shows it.
    var amount: Double {
        Double(min(max(info.litPercent, 2), 70))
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
    var loopLength: Double { max(design.loopSeconds, 0.05) }

    /// Seconds between two frames on the badge.
    var frameInterval: Double { 1 / Badge.framesPerSecond[min(max(design.speed, 1), 8) - 1] }

    var isAnimating: Bool { isPlaying && !isTurning && !design.isStill }

    func phase(at date: Date) -> Double {
        if design.isStill { return 0 }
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

    /// The moment of the loop, 0 to 1, that the scope and the turning pad draw.
    func moment(at date: Date) -> Double {
        design.isStill ? design.moment : phase(at: date)
    }

    // MARK: Kept designs

    func say(_ text: String) {
        notice = text
        noticeCount += 1
        let shown = noticeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.noticeCount == shown { self?.notice = "" }
        }
    }

    func keep() {
        var copy = design
        // Only the part that shows is kept, as before. A 3D shape over "My pattern" needs both.
        if !copy.isText { copy.x = TextSettings() }
        if copy.isText {
            copy.ls = [Layer("wave")]
            copy.g = PatternSettings()
            copy.o = DesignCleaner.clean(nil).o
        } else if copy.isSolid {
            if copy.o.bg != "mine" {
                copy.ls = [Layer("wave")]
                copy.g = PatternSettings()
            }
        } else {
            copy.o = DesignCleaner.clean(nil).o
        }
        if copy.name.isEmpty { copy.name = "Design \(kept.count + 1)" }
        kept.insert(KeptDesign(design: copy), at: 0)
        if kept.count > AppState.maxKept { kept.removeLast(kept.count - AppState.maxKept) }
        scheduleSave()
        say("Kept in My Designs")
    }

    func open(_ item: KeptDesign) {
        let d = item.design
        var next = design.mixed(with: d)
        if d.isSolid && d.o.bg == "mine" {
            next.ls = d.ls
            next.g = d.g
        }
        commit(next, key: nil, named: "Open Design")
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
        for id in ids { thumbnails.forget(id.uuidString) }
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
        guard var d = DesignFile.design(from: data) else { return false }
        if d.name.isEmpty { d.name = DesignCleaner.word(fileName) }
        kept.insert(KeptDesign(design: d), at: 0)
        if kept.count > AppState.maxKept { kept.removeLast(kept.count - AppState.maxKept) }
        scheduleSave()
        return true
    }

    // MARK: Output

    /// The current design with frames that belong to it. Computes them now if the preview is still behind.
    private func current() -> (design: Design, frames: [Frame], shades: [Shades]?) {
        if rendered == design && renderedFirmware == firmware && !wholeFrames.isEmpty {
            return (design, wholeFrames, wholeShades)
        }
        let film = FrameRenderer(design).film()
        return (design, film?.frames ?? [], film?.shades)
    }

    var exportName: String {
        design.name.isEmpty ? "Function" : design.name
    }

    func badgeMagicJSON() -> String {
        let now = current()
        return Export.badgeMagicJSON(Export.messages(for: now.design, frames: now.frames))
    }

    /// For the share menu: made from the frames on screen, so that building the menu never has to wait.
    var sharedBadgeMagicJSON: String {
        Export.badgeMagicJSON(Export.messages(for: rendered, frames: wholeFrames))
    }

    func editorCode() -> String {
        let now = current()
        return Export.editorCode(for: now.design, frames: now.frames)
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
                container = try Export.container(for: now.design, frames: now.frames, shades: now.shades)
            }
            // The data for the original firmware goes along whenever it can hold the design, so that the
            // same tap works on a badge that turns out to have it.
            var legacy: [UInt8]?
            if container == nil {
                legacy = try Export.encode(Export.messages(for: now.design, frames: now.frames))
            } else if now.shades == nil {
                legacy = try? Export.encode(Export.messages(for: now.design, frames: now.frames))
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
        AppState(design: design, kept: kept, careful: careful, hasSent: hasSent, hasTurned: hasTurned, ledTint: ledTint,
                 firmware: firmware)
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
            for item in old.kept.reversed() where !self.kept.contains(where: { $0.design == item.design }) {
                self.kept.insert(item, at: 0)
            }
            if self.kept.count > AppState.maxKept { self.kept.removeLast(self.kept.count - AppState.maxKept) }
            if replaceDesign && !self.hasEdited {
                self.design = old.design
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
