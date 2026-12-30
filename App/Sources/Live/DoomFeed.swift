import CoreGraphics
import Foundation
import GameController
import Observation

/// Doom as a stream of pictures, and the game files it plays.
///
/// The game runs on a thread of its own, in `App/Doom`. Here its pictures are fetched on the main thread,
/// a fixed number of times a second, and keys are handed to it. Everything here is called on the main thread.
///
/// The game can only be started once while the app runs: it keeps what it knows in fixed places and
/// can not be set back. Leaving the Live screen pauses it, and coming back goes on where it was.
///
/// Together with `DoomKeys.swift` this is all of the app that knows the game. `LiveController` holds it
/// as one of its feeds.
@Observable
final class DoomFeed: LiveFeed {
    enum Phase: Equatable {
        /// No game file has been chosen, or the chosen one can not be played.
        case needsFile
        case loading
        case playing
        /// The game gave up. It stays that way until the app is opened again.
        case ended
    }

    /// What the screen shows about the game.
    struct Status: Equatable {
        var phase = Phase.needsFile
        /// The game files in the app's folder, by name.
        var files: [String] = []
        /// The file to play, and the one the running game was started with.
        var chosen: String?
        var started: String?
        /// Why the game does not run, in words for the user.
        var message: String?
    }

    /// Called with each new picture: as greys for the badge, and in colour for the display.
    @ObservationIgnored var onImage: ((GreyImage, CGImage?) -> Void)?
    /// Called when `message` has changed.
    @ObservationIgnored var onMessage: (() -> Void)?
    /// Called when the player chose Quit Game in the game's own menu.
    @ObservationIgnored var onQuit: (() -> Void)?

    private(set) var status = Status()
    var message: String? { status.message }
    var startLook: LiveLook { DoomPicture.startLook }

    /// Pictures a second, at most. The badge does not get more through.
    static let rate = 30.0

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var pixels = [UInt32](repeating: 0, count: DoomPicture.width * DoomPicture.height)
    @ObservationIgnored private var pictureNumber: UInt32 = 0
    /// The keys a game controller holds down, so that it only lets go of its own.
    @ObservationIgnored private var controllerKeys = Set<UInt8>()
    @ObservationIgnored private var controllerWeapon = false
    /// The weapon the WEAPON key chose last, 1 to 7, and whether its key is down.
    @ObservationIgnored private var weapon = 2
    @ObservationIgnored private var weaponKey: UInt8?

    private var chosen: String? {
        get { UserDefaults.standard.string(forKey: "doomFile") }
        set { UserDefaults.standard.set(newValue, forKey: "doomFile") }
    }

    // MARK: Game files

    /// The app's own folder, which the Files app shows as "LED Lab".
    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    /// Looks into the folder again, for files that were put there with the Files app.
    func refresh() {
        var next = status
        let names: [String] = (try? FileManager.default.contentsOfDirectory(atPath: DoomFeed.folder.path)) ?? []
        next.files = names.filter { DoomFile.hasGameName($0) }.sorted { $0.lowercased() < $1.lowercased() }
        var wanted: String? = chosen
        if let name = wanted, !next.files.contains(name) { wanted = nil }
        // A running game stays the choice. Otherwise the first file is as good as any.
        next.chosen = wanted ?? next.started ?? next.files.first
        if next.phase == .needsFile && next.chosen == nil { next.message = nil }
        set(next)
    }

    /// Copies a file from elsewhere into the app's folder and chooses it.
    /// Returns nil, or what is wrong with the file in words for the user.
    func add(from url: URL) -> String? {
        let allowed: Bool = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        if let problem = DoomFile.problem(at: url) { return problem }
        var name: String = url.lastPathComponent
        if !DoomFile.hasGameName(name) { name += ".wad" }
        let target: URL = DoomFeed.folder.appendingPathComponent(name)
        if url.standardizedFileURL != target.standardizedFileURL {
            do {
                let manager = FileManager.default
                try manager.createDirectory(at: DoomFeed.folder, withIntermediateDirectories: true)
                // First beside it, so that a copy that breaks off leaves no half file under the real name.
                let part: URL = DoomFeed.folder.appendingPathComponent("." + name + ".part")
                try? manager.removeItem(at: part)
                try manager.copyItem(at: url, to: part)
                if manager.fileExists(atPath: target.path) {
                    _ = try manager.replaceItemAt(target, withItemAt: part)
                } else {
                    try manager.moveItem(at: part, to: target)
                }
            } catch {
                return "The file could not be copied into LED Lab. Check that the phone has room for it."
            }
        }
        refresh()
        return choose(name)
    }

    /// Chooses the file to play. Returns nil, or a note for the user when the choice can not take effect now.
    @discardableResult
    func choose(_ name: String) -> String? {
        guard status.files.contains(name) else { return nil }
        chosen = name
        var next = status
        next.chosen = name
        set(next)
        if let started = status.started {
            return started == name ? nil : "Close LED Lab and open it again to play " + name + ". One game runs at a time."
        }
        if timer != nil { begin() }
        return status.phase == .needsFile ? status.message : nil
    }

    // MARK: Running

    /// Starts the game, or goes on with it.
    func start() {
        refresh()
        if status.started == nil {
            begin()
        } else {
            labdoom_set_running(1)
        }
        timer?.invalidate()
        let next = Timer(timeInterval: 1 / DoomFeed.rate, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // In the common modes, so that the game is drawn while a finger is on a knob.
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    /// Pauses the game. Its clock stands still until `start`.
    func stop() {
        timer?.invalidate()
        timer = nil
        controllerKeys = []
        weaponKey = nil
        labdoom_set_running(0)
    }

    private func begin() {
        guard status.started == nil, status.phase != .ended, let name = status.chosen else { return }
        var next = status
        let file: URL = DoomFeed.folder.appendingPathComponent(name)
        if let problem = DoomFile.problem(at: file) {
            next.phase = .needsFile
            next.message = name + ": " + problem
            set(next)
            return
        }
        // Saved games are kept for each game file by itself, and not where the Files app shows them.
        let base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let saves: URL = base.appendingPathComponent("Doom").appendingPathComponent(name.lowercased())
        try? FileManager.default.createDirectory(at: saves, withIntermediateDirectories: true)
        _ = labdoom_start(file.path, saves.path + "/")
        next.started = name
        next.phase = .loading
        next.message = nil
        set(next)
    }

    private func tick() {
        guard status.started != nil else { return }
        let state: Int = Int(labdoom_state())
        if state == Int(LABDOOM_FAILED) {
            if status.phase != .ended {
                var next = status
                next.phase = .ended
                let words: String = String(cString: labdoom_error()).trimmingCharacters(in: .whitespacesAndNewlines)
                next.message = "Doom stopped" + (words.isEmpty ? "." : ": " + words) + " Close LED Lab and open it again to play."
                set(next)
            }
            return
        }
        readController()
        let number: UInt32 = pixels.withUnsafeMutableBufferPointer { labdoom_copy_frame($0.baseAddress, pictureNumber) }
        if number != 0 && number != pictureNumber {
            pictureNumber = number
            if status.phase != .playing {
                var next = status
                next.phase = .playing
                set(next)
            }
            onImage?(DoomPicture.grey(pixels), DoomFeed.image(pixels))
        }
        if labdoom_take_quit() != 0 { onQuit?() }
    }

    private func set(_ next: Status) {
        guard next != status else { return }
        let changed: Bool = next.message != status.message
        status = next
        if changed { onMessage?() }
    }

    private static func image(_ pixels: [UInt32]) -> CGImage? {
        let data: Data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        // A pixel is 0x00RRGGBB: blue first in memory, and one byte that means nothing.
        let layout = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        return CGImage(width: DoomPicture.width, height: DoomPicture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: DoomPicture.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: layout,
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    // MARK: Keys

    /// The keys of the game that the app has controls for.
    enum Key {
        case forward, back, left, right, stepLeft, stepRight, fire, use, menu, confirm, map, yes

        var code: UInt8 {
            switch self {
            case .forward: return UInt8(LABDOOM_KEY_UP)
            case .back: return UInt8(LABDOOM_KEY_DOWN)
            case .left: return UInt8(LABDOOM_KEY_LEFT)
            case .right: return UInt8(LABDOOM_KEY_RIGHT)
            case .stepLeft: return UInt8(LABDOOM_KEY_STRAFE_LEFT)
            case .stepRight: return UInt8(LABDOOM_KEY_STRAFE_RIGHT)
            case .fire: return UInt8(LABDOOM_KEY_FIRE)
            case .use: return UInt8(LABDOOM_KEY_USE)
            case .menu: return UInt8(LABDOOM_KEY_ESCAPE)
            case .confirm: return UInt8(LABDOOM_KEY_ENTER)
            case .map: return UInt8(LABDOOM_KEY_TAB)
            case .yes: return UInt8(ascii: "y")
            }
        }
    }

    func press(_ key: Key, _ down: Bool) {
        labdoom_key(down ? 1 : 0, key.code)
    }

    /// The WEAPON key: each press takes the next weapon, by its number key. The game skips those not yet found.
    func pressWeapon(_ down: Bool) {
        if down {
            guard weaponKey == nil else { return }
            weapon = weapon % 7 + 1
            let key: UInt8 = UInt8(ascii: "0") + UInt8(weapon)
            weaponKey = key
            labdoom_key(1, key)
        } else if let key = weaponKey {
            weaponKey = nil
            labdoom_key(0, key)
        }
    }

    /// A game controller, if one is connected: stick or pad to walk and turn, the right stick or the shoulder
    /// keys to step aside, A or the right trigger to fire and to confirm, B to open, X for the next weapon,
    /// Y for the map, and the menu key for the menu.
    private func readController() {
        var held = Set<UInt8>()
        var wantsWeapon = false
        if let pad = GCController.current?.extendedGamepad {
            let x: Float = pad.leftThumbstick.xAxis.value, y: Float = pad.leftThumbstick.yAxis.value
            let side: Float = pad.rightThumbstick.xAxis.value
            if pad.dpad.up.isPressed || y > 0.4 { held.insert(Key.forward.code) }
            if pad.dpad.down.isPressed || y < -0.4 { held.insert(Key.back.code) }
            if pad.dpad.left.isPressed || x < -0.4 { held.insert(Key.left.code) }
            if pad.dpad.right.isPressed || x > 0.4 { held.insert(Key.right.code) }
            if pad.leftShoulder.isPressed || side < -0.4 { held.insert(Key.stepLeft.code) }
            if pad.rightShoulder.isPressed || side > 0.4 { held.insert(Key.stepRight.code) }
            if pad.buttonA.isPressed || pad.rightTrigger.isPressed {
                held.insert(Key.fire.code)
                held.insert(Key.confirm.code)
            }
            if pad.buttonB.isPressed { held.insert(Key.use.code) }
            if pad.buttonY.isPressed { held.insert(Key.map.code) }
            if pad.buttonMenu.isPressed { held.insert(Key.menu.code) }
            wantsWeapon = pad.buttonX.isPressed
        }
        for key in controllerKeys.subtracting(held) { labdoom_key(0, key) }
        for key in held.subtracting(controllerKeys) { labdoom_key(1, key) }
        controllerKeys = held
        if wantsWeapon != controllerWeapon {
            controllerWeapon = wantsWeapon
            pressWeapon(wantsWeapon)
        }
    }
}
