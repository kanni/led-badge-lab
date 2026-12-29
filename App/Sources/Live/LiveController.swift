import CoreGraphics
import Foundation
import Observation

/// What the badge shows live.
enum LiveSource: String, CaseIterable {
    /// A part of the camera's picture.
    case camera
    /// What is said, as a line of text that follows the voice.
    case subtitles
    /// The game Doom, played in the app: a strip of its picture.
    case doom
}

/// The Live screen's state: the camera, the microphone or the game, how what they give becomes a frame,
/// and the frame itself.
/// Each picture, and each step of the line of text, is turned into the 44 x 11 LEDs here, shown in the app
/// and handed to the badge.
@Observable
final class LiveController {
    private(set) var source = LiveSource.camera
    /// How spoken words are lettered. Changed with `editSubtitles`.
    private(set) var subtitleLook = SubtitleLook()
    /// The end of what was said, for the display.
    private(set) var caption = ""
    /// The language that is listened for, such as en-US, and the ones to choose from.
    private(set) var language = ""
    private(set) var languages: [String] = []

    /// How the camera's picture becomes a frame, and how the game's does. Changed with `edit`.
    private var cameraLook = LiveLook()
    private var gameLook = DoomPicture.startLook
    /// The one of the two that is in use.
    var look: LiveLook { source == .doom ? gameLook : cameraLook }
    /// The game: its files, and whether it runs.
    private(set) var game = DoomFeed.Status()
    /// What the badge shows now.
    private(set) var shades: Shades = Shade.dark
    /// The picture of the camera or of the game for the display, and its size in pixels.
    private(set) var picture: CGImage?
    private(set) var pictureWidth = 0
    private(set) var pictureHeight = 0
    /// Why there is no picture, in words for the user.
    private(set) var problem: String?
    private(set) var usesFront = false
    /// True while the picture stands still. The controls still work on it.
    private(set) var isFrozen = false
    private(set) var isRunning = false

    @ObservationIgnored weak var send: SendController?
    /// Called when the player chose Quit Game in Doom's own menu.
    @ObservationIgnored var onQuitGame: (() -> Void)?
    @ObservationIgnored private let doom = DoomFeed()
    @ObservationIgnored private let camera = CameraFeed()
    @ObservationIgnored private var last = GreyImage()
    @ObservationIgnored private let speech = SpeechFeed()
    @ObservationIgnored private var ticker = SubtitleTicker()
    @ObservationIgnored private var transcript = ""
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var stepsSinceSend = 0
    /// True while the Live screen is open but the app is not in front.
    @ObservationIgnored private var isResting = false

    init() {
        speech.onText = { [weak self] text in
            self?.hear(text)
        }
        speech.onProblem = { [weak self] text in
            guard let self = self, self.source == .subtitles else { return }
            if self.problem != text { self.problem = text }
        }
        camera.onImage = { [weak self] image in
            self?.take(image)
        }
        camera.onProblem = { [weak self] text in
            guard let self = self, self.source == .camera else { return }
            if self.problem != text { self.problem = text }
        }
        doom.onImage = { [weak self] grey, colour in
            self?.take(grey, ofGame: colour)
        }
        doom.onStatus = { [weak self] in
            self?.followGame()
        }
        doom.onQuit = { [weak self] in
            self?.onQuitGame?()
        }
    }

    /// The part of the picture that the badge shows, in pixels of the picture.
    var window: LiveImage.Window {
        LiveImage.window(width: pictureWidth, height: pictureHeight, look: look)
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        isResting = false
        isFrozen = false
        startSource()
    }

    /// Stops the camera or the microphone, and the connection to the badge if there is one.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        isResting = false
        stopSource()
        send?.stopLive()
    }

    /// The app left the screen, or came back. Without it in front nothing is filmed and nothing is listened to.
    func setInFront(_ inFront: Bool) {
        guard isRunning, inFront == isResting else { return }
        isResting = !inFront
        if inFront {
            startSource()
        } else {
            stopSource()
        }
    }

    /// Changes what the badge shows. A connection to the badge stays.
    func setSource(_ next: LiveSource) {
        guard next != source else { return }
        if isRunning && !isResting { stopSource() }
        source = next
        problem = nil
        // The picture of the source before is not this one's.
        picture = nil
        last = GreyImage()
        isFrozen = false
        if next == .doom { followGame() }
        if isRunning && !isResting { startSource() }
    }

    private func startSource() {
        switch source {
        case .camera:
            camera.start(front: usesFront)
        case .subtitles:
            if languages.isEmpty {
                languages = SpeechFeed.languages()
                if !languages.contains(language) { language = languages.first ?? "en-US" }
            }
            ticker.clear()
            transcript = ""
            caption = ""
            shades = Shade.dark
            speech.clear()
            speech.start(language: language)
            // The line moves by itself, also while nobody speaks.
            clock?.invalidate()
            let timer = Timer(timeInterval: 1 / SubtitleTicker.rate, repeats: true) { [weak self] _ in
                self?.stepSubtitles()
            }
            // In the common modes, so that the line keeps moving while a finger is on a knob.
            RunLoop.main.add(timer, forMode: .common)
            clock = timer
        case .doom:
            doom.start()
        }
    }

    private func stopSource() {
        camera.stop()
        speech.stop()
        doom.stop()
        clock?.invalidate()
        clock = nil
    }

    // MARK: Subtitles

    func editSubtitles(_ change: (inout SubtitleLook) -> Void) {
        var next = subtitleLook
        change(&next)
        guard next != subtitleLook else { return }
        subtitleLook = next
        ticker.hear(transcript, look: next)
    }

    /// Steps to the next language of the user's that the recogniser knows.
    func nextLanguage() {
        guard languages.count > 1, let index = languages.firstIndex(of: language) else { return }
        language = languages[(index + 1) % languages.count]
        if isRunning && source == .subtitles { speech.start(language: language) }
    }

    /// Takes the text off the badge and forgets it. Listening goes on.
    func clearSubtitles() {
        ticker.clear()
        transcript = ""
        caption = ""
        speech.clear()
    }

    private func hear(_ text: String) {
        guard isRunning, source == .subtitles else { return }
        transcript = text
        ticker.hear(text, look: subtitleLook)
        let end: String = String(text.suffix(160))
        if end != caption { caption = end }
        // Words that left the badge long ago are forgotten, so that an hour of talk stays light.
        let settled: Int = speech.settledWords
        if settled > 400 {
            speech.drop(words: 300)
            ticker.dropped(300)
            transcript = transcript.split(whereSeparator: { $0.isWhitespace }).dropFirst(300).joined(separator: " ")
        }
    }

    private func stepSubtitles() {
        guard isRunning, source == .subtitles else { return }
        let next: Shades = Shade.of(ticker.step())
        stepsSinceSend += 1
        let changed: Bool = next != shades
        if changed { shades = next }
        // A standing line is sent again once a second, in case a frame was lost on the way.
        if changed || stepsSinceSend >= Int(SubtitleTicker.rate) {
            stepsSinceSend = 0
            send?.showLive(next)
        }
    }

    // MARK: Camera

    func edit(_ change: (inout LiveLook) -> Void) {
        var next = look
        change(&next)
        guard next != look else { return }
        if source == .doom {
            gameLook = next
        } else {
            cameraLook = next
        }
        // A picture that stands still is worked on again. A moving one brings the change with its next frame.
        if isFrozen { show() }
    }

    func setFront(_ front: Bool) {
        guard front != usesFront else { return }
        usesFront = front
        // A camera that looks at the user shows them as a mirror would.
        cameraLook.mirror = front
        isFrozen = false
        if isRunning && source == .camera { camera.start(front: front) }
    }

    func setFrozen(_ frozen: Bool) {
        guard frozen != isFrozen else { return }
        isFrozen = frozen
    }

    private func take(_ image: GreyImage) {
        guard isRunning, source == .camera, !isFrozen, !image.isEmpty else { return }
        last = image
        if pictureWidth != image.width { pictureWidth = image.width }
        if pictureHeight != image.height { pictureHeight = image.height }
        picture = LiveController.cgImage(image)
        show()
    }

    private func show() {
        guard !last.isEmpty else { return }
        let next: Shades = LiveImage.shades(last, look: look)
        if next != shades { shades = next }
        // Sent even when nothing changed: a frame that was lost on the way is made good by the next one.
        send?.showLive(next)
    }

    // MARK: Doom

    /// The keys of the game. They do nothing while another source shows.
    func press(_ key: DoomFeed.Key, _ down: Bool) {
        guard source == .doom || !down else { return }
        doom.press(key, down)
    }

    func pressWeapon(_ down: Bool) {
        guard source == .doom || !down else { return }
        doom.pressWeapon(down)
    }

    /// Chooses the game file to play. Returns nil, or a note for the user.
    func chooseGame(_ name: String) -> String? {
        doom.choose(name)
    }

    /// Takes a game file from elsewhere into the app. Returns nil, or what is wrong with it.
    func addGame(from url: URL) -> String? {
        doom.add(from: url)
    }

    /// Looks for game files that were put into the app's folder with the Files app.
    func findGames() {
        doom.refresh()
    }

    private func followGame() {
        let next: DoomFeed.Status = doom.status
        if next != game { game = next }
        guard source == .doom else { return }
        if problem != next.message { problem = next.message }
    }

    private func take(_ image: GreyImage, ofGame colour: CGImage?) {
        guard isRunning, source == .doom, !image.isEmpty else { return }
        last = image
        if pictureWidth != image.width { pictureWidth = image.width }
        if pictureHeight != image.height { pictureHeight = image.height }
        picture = colour
        show()
    }

    private static func cgImage(_ image: GreyImage) -> CGImage? {
        guard !image.isEmpty, let provider = CGDataProvider(data: Data(image.pixels) as CFData) else { return nil }
        return CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
