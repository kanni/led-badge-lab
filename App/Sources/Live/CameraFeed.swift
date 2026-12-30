import AVFoundation
import Foundation

/// The camera as a stream of grey pictures, upright however the device is held.
///
/// The session is set up and run on its own queue. Pictures and problems are handed over on the main thread.
/// A picture is only handed over when the one before it has been taken, so a slow screen never piles them up.
final class CameraFeed: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Called on the main thread.
    var onImage: ((GreyImage) -> Void)?
    /// Called on the main thread with a message for the user, or nil when the camera runs.
    var onProblem: ((String?) -> Void)?

    /// Pictures a second, at most. The badge does not get more through.
    static let rate = 24.0
    /// The shorter side of a picture is brought down to about this many pixels.
    static let shortSide = 480

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "ledlab.camera", qos: .userInitiated)
    private let lock = NSLock()

    // Only touched on `queue`.
    private var input: AVCaptureDeviceInput?
    private var hasOutput = false
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?
    private var lastTime = 0.0

    // Guarded by `lock`.
    private var isWanted = false
    private var isDelivering = false

    /// Starts the camera, asking for permission the first time.
    func start(front: Bool) {
        setWanted(true)
        #if DEBUG
        // A screenshot must not leave the system's permission question on the screen.
        if ProcessInfo.processInfo.arguments.contains("-demo") { return }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run(front: front)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self = self else { return }
                if granted {
                    self.run(front: front)
                } else {
                    self.report("LED Lab is not allowed to use the camera. Turn Camera on for LED Lab in the Settings app.")
                }
            }
        default:
            report("LED Lab is not allowed to use the camera. Turn Camera on for LED Lab in the Settings app.")
        }
    }

    func stop() {
        setWanted(false)
        queue.async { [weak self] in
            guard let self = self else { return }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func setWanted(_ value: Bool) {
        lock.lock()
        isWanted = value
        lock.unlock()
    }

    private var wanted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isWanted
    }

    private func report(_ problem: String?) {
        DispatchQueue.main.async { [weak self] in
            self?.onProblem?(problem)
        }
    }

    private func run(front: Bool) {
        queue.async { [weak self] in
            guard let self = self, self.wanted else { return }
            guard self.configure(front: front) else {
                self.report("No camera was found on this device.")
                return
            }
            if !self.session.isRunning { self.session.startRunning() }
            self.report(nil)
        }
    }

    /// Puts the wanted camera in. Returns false if there is none.
    private func configure(front: Bool) -> Bool {
        let position: AVCaptureDevice.Position = front ? .front : .back
        if let current = input, current.device.position == position, hasOutput { return true }
        let found: AVCaptureDevice? = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(for: .video)
        guard let device = found, let next = try? AVCaptureDeviceInput(device: device) else { return false }

        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        if let old = input {
            session.removeInput(old)
            input = nil
        }
        guard session.canAddInput(next) else {
            session.commitConfiguration()
            return false
        }
        session.addInput(next)
        input = next
        if !hasOutput {
            // The first plane of this format is the grey picture by itself.
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                return false
            }
            session.addOutput(output)
            hasOutput = true
        }
        session.commitConfiguration()

        // Upright pictures, however the device is held and whichever camera it is.
        observation = nil
        let turning = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        coordinator = turning
        turn(to: turning.videoRotationAngleForHorizonLevelCapture)
        observation = turning.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.new]) { [weak self] object, _ in
            let angle: CGFloat = object.videoRotationAngleForHorizonLevelCapture
            self?.queue.async {
                self?.turn(to: angle)
            }
        }
        return true
    }

    private func turn(to angle: CGFloat) {
        guard let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    // MARK: Pictures

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now: Double = CFAbsoluteTimeGetCurrent()
        guard now - lastTime >= 1 / Self.rate || now < lastTime else { return }
        lock.lock()
        let busy: Bool = isDelivering || !isWanted
        lock.unlock()
        guard !busy, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let image = Self.grey(from: buffer) else { return }
        lastTime = now
        lock.lock()
        isDelivering = true
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.wanted { self.onImage?(image) }
            self.lock.lock()
            self.isDelivering = false
            self.lock.unlock()
        }
    }

    /// The grey plane of a camera picture, made smaller by a whole factor: each pixel the average of a square.
    static func grey(from buffer: CVPixelBuffer) -> GreyImage? {
        guard CVPixelBufferGetPlaneCount(buffer) >= 1 else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let fullWidth: Int = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let fullHeight: Int = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let rowBytes: Int = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let step: Int = max(min(fullWidth, fullHeight) / shortSide, 1)
        let width: Int = fullWidth / step, height: Int = fullHeight / step
        guard width > 0, height > 0 else { return nil }
        let source = base.assumingMemoryBound(to: UInt8.self)
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBufferPointer { out in
            for y in 0..<height {
                for x in 0..<width {
                    var sum = 0
                    for dy in 0..<step {
                        let line = source + (y * step + dy) * rowBytes + x * step
                        for dx in 0..<step { sum += Int(line[dx]) }
                    }
                    out[y * width + x] = UInt8(sum / (step * step))
                }
            }
        }
        return GreyImage(width: width, height: height, pixels: pixels)
    }
}
