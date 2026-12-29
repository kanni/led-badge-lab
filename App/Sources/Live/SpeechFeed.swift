import AVFoundation
import Foundation
import Speech

/// The microphone as a stream of text: what was said so far, each time the recogniser knows more.
///
/// It listens with whatever microphone the system has chosen, which is the one of the earphones when
/// they are in. Recognition runs on the device wherever the language allows it. The recogniser ends a
/// stretch of speech after a pause; listening then goes on at once and the text continues.
/// Everything here runs on the main thread; text and problems are handed over there as well.
final class SpeechFeed {
    /// Called with everything that was said since `start` or `clear`.
    var onText: ((String) -> Void)?
    /// Called with a message for the user, or nil when listening.
    var onProblem: ((String?) -> Void)?

    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var observer: NSObjectProtocol?
    private var isWanted = false
    private var hasTap = false
    private var language = ""
    /// Counts the stretches of listening, so that a late answer of an old one is not taken for the new one.
    private var round = 0

    /// What earlier stretches gave, and what the running one has so far.
    private var said = ""
    private var saying = ""

    private var whole: String {
        if said.isEmpty { return saying }
        return saying.isEmpty ? said : said + " " + saying
    }

    // MARK: Languages

    /// The languages to choose from: those of the user that the recogniser knows, in the user's order.
    static func languages() -> [String] {
        let known: [String] = SFSpeechRecognizer.supportedLocales().map { $0.identifier.replacingOccurrences(of: "_", with: "-") }
        var list: [String] = []
        let wanted: [String] = Locale.preferredLanguages + [Locale.current.identifier.replacingOccurrences(of: "_", with: "-")]
        for want in wanted {
            let code: String = String(want.split(separator: "-").first ?? "")
            let match: String? = known.first { $0 == want }
                ?? known.filter { $0.split(separator: "-").first.map(String.init) == code }.sorted().first
            if let match = match, !list.contains(match) { list.append(match) }
        }
        if list.isEmpty { list = ["en-US"] }
        return list
    }

    // MARK: Called by the app

    func start(language: String) {
        if isWanted && task != nil {
            // Another language while listening: what was said stays, the next stretch listens for the new one.
            self.language = language
            settle()
            listen()
            return
        }
        isWanted = true
        self.language = language
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self = self, self.isWanted else { return }
                guard status == .authorized else {
                    self.onProblem?("LED Lab is not allowed to recognise speech. Turn Speech Recognition on for LED Lab in the Settings app.")
                    return
                }
                AVAudioApplication.requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard self.isWanted else { return }
                        if granted {
                            self.listen()
                        } else {
                            self.onProblem?("LED Lab is not allowed to use the microphone. Turn Microphone on for LED Lab in the Settings app.")
                        }
                    }
                }
            }
        }
    }

    func stop() {
        guard isWanted else { return }
        isWanted = false
        round += 1
        endTask()
        if engine.isRunning { engine.stop() }
        removeTap()
        if let observer = observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Forgets what was said. Listening goes on.
    func clear() {
        said = ""
        saying = ""
        if isWanted && task != nil {
            // The running stretch would bring its words back with its next answer.
            listen()
        }
        onText?("")
    }

    /// Forgets the first words, which nobody shows any more.
    func drop(words count: Int) {
        let all = said.split(whereSeparator: { $0.isWhitespace })
        said = all.dropFirst(count).joined(separator: " ")
    }

    /// How many words earlier stretches gave. Only those can be dropped.
    var settledWords: Int {
        said.split(whereSeparator: { $0.isWhitespace }).count
    }

    // MARK: Listening

    /// Starts a stretch of listening, ending the one before it.
    private func listen() {
        guard isWanted else { return }
        round += 1
        let mine: Int = round
        endTask()
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)) else {
            onProblem?("Speech in this language is not recognised on this device.")
            return
        }
        guard recognizer.isAvailable else {
            onProblem?("Speech recognition is not available right now. Try again in a moment.")
            return
        }
        self.recognizer = recognizer

        do {
            // The earphones' microphone is used when they are in: the system picks the route.
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            onProblem?("The microphone could not be started. Close other apps that use it and try again.")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        // On the device where the language allows it: nothing that is said leaves the phone then.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request

        if engine.isRunning { engine.stop() }
        removeTap()
        let input: AVAudioInputNode = engine.inputNode
        let format: AVAudioFormat = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            onProblem?("No microphone was found.")
            return
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
            request?.append(buffer)
        }
        hasTap = true
        engine.prepare()
        do {
            try engine.start()
        } catch {
            removeTap()
            onProblem?("The microphone could not be started. Close other apps that use it and try again.")
            return
        }
        if observer == nil {
            // Earphones that go in or out change the microphone. Listening starts again with the new one.
            observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                guard let self = self, self.isWanted else { return }
                self.settle()
                self.listen()
            }
        }

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text: String? = result?.bestTranscription.formattedString
            let isFinal: Bool = result?.isFinal ?? false
            let failed: Bool = error != nil
            DispatchQueue.main.async {
                guard let self = self, self.isWanted, self.round == mine else { return }
                if let text = text {
                    self.saying = text
                    self.onText?(self.whole)
                }
                // On the device a stretch can go on for as long as someone talks. It is ended now and then,
                // so that its text does not grow without end.
                let isLong: Bool = self.saying.utf8.count > 2400
                if isFinal || failed || isLong {
                    // A pause ended the stretch, or nothing was heard for a while. The text stays; listening goes on.
                    self.settle()
                    DispatchQueue.main.asyncAfter(deadline: .now() + (failed ? 0.5 : 0.05)) {
                        if self.isWanted && self.round == mine { self.listen() }
                    }
                }
            }
        }
        onProblem?(nil)
    }

    /// What the running stretch has so far becomes part of what was said.
    private func settle() {
        said = whole
        saying = ""
    }

    private func endTask() {
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
    }

    private func removeTap() {
        guard hasTap else { return }
        engine.inputNode.removeTap(onBus: 0)
        hasTap = false
    }
}
