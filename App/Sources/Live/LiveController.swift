import CoreGraphics
import Foundation
import Observation

/// The Live screen's state: the camera, how its picture becomes a frame, and the frame itself.
/// Each picture is turned into the 44 x 11 LEDs here, shown in the app and handed to the badge.
@Observable
final class LiveController {
    /// How the picture becomes a frame. Changed with `edit`.
    private(set) var look = LiveLook()
    /// What the badge shows now.
    private(set) var shades: Shades = Shade.dark
    /// The camera's picture for the display, and its size in pixels.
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
    @ObservationIgnored private let camera = CameraFeed()
    @ObservationIgnored private var last = GreyImage()

    init() {
        camera.onImage = { [weak self] image in
            self?.take(image)
        }
        camera.onProblem = { [weak self] text in
            guard let self = self else { return }
            if self.problem != text { self.problem = text }
        }
    }

    /// The part of the picture that the badge shows, in pixels of the picture.
    var window: LiveImage.Window {
        LiveImage.window(width: pictureWidth, height: pictureHeight, look: look)
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        isFrozen = false
        camera.start(front: usesFront)
    }

    /// Stops the camera, and the connection to the badge if there is one.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        camera.stop()
        send?.stopLive()
    }

    func edit(_ change: (inout LiveLook) -> Void) {
        var next = look
        change(&next)
        guard next != look else { return }
        look = next
        // A picture that stands still is worked on again. A moving one brings the change with its next frame.
        if isFrozen { show() }
    }

    func setFront(_ front: Bool) {
        guard front != usesFront else { return }
        usesFront = front
        // A camera that looks at the user shows them as a mirror would.
        look.mirror = front
        isFrozen = false
        if isRunning { camera.start(front: front) }
    }

    func setFrozen(_ frozen: Bool) {
        guard frozen != isFrozen else { return }
        isFrozen = frozen
    }

    private func take(_ image: GreyImage) {
        guard isRunning, !isFrozen, !image.isEmpty else { return }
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

    private static func cgImage(_ image: GreyImage) -> CGImage? {
        guard !image.isEmpty, let provider = CGDataProvider(data: Data(image.pixels) as CFData) else { return nil }
        return CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
