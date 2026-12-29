import Darwin
import Foundation

/// Flashes by running the command-line tool wchisp, which speaks the protocol of the chip's bootloader.
///
/// The one command ever run is `wchisp flash <file>`: erase, write, verify, restart. It reads the
/// configuration of the chip and never writes it. The `config` commands of the tool are never run: on the
/// Micro USB board `config reset` switches on the reset pin, which is an LED pin there.
struct WchispFlasher: Flasher {
    /// Gets every line the tool prints, cleaned up, each with its line end. May be called from any thread.
    var log: (@Sendable (String) -> Void)?

    init() {}

    /// The tool inside the app, or else one the user installed. Nil if there is none that can be run.
    static func locateTool() -> URL? {
        var candidates: [URL] = []
        if let bundled = Bundle.main.url(forResource: "wchisp", withExtension: nil) {
            candidates.append(bundled)
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        candidates.append(home.appendingPathComponent(".cargo/bin/wchisp"))
        candidates.append(URL(fileURLWithPath: "/opt/homebrew/bin/wchisp"))
        candidates.append(URL(fileURLWithPath: "/usr/local/bin/wchisp"))

        let files = FileManager.default
        for candidate in candidates {
            var isDirectory: ObjCBool = false
            if files.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
               !isDirectory.boolValue,
               files.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    /// Cancelling the task does not stop the flash: a badge that is half written has no firmware.
    func flash(_ file: URL, progress: @escaping @Sendable (FlashProgress) -> Void) async throws {
        guard let tool = Self.locateTool() else { throw FlashError.toolMissing }
        let log = self.log
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            // The tool is waited for on a thread of its own, so that no thread of the app is held up.
            let thread = Thread {
                do {
                    try Self.run(tool: tool, file: file, progress: progress, log: log)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            thread.name = "wchisp"
            thread.start()
        }
    }

    /// With no output for this long the tool is taken to hang. Its longest silent step, the erase, gives up
    /// after 5 seconds by itself.
    private static let silenceLimit: TimeInterval = 120
    private static let logLimit = 16 * 1024

    /// Runs the tool and returns when it has ended. Throws a `FlashError` if the flash failed.
    private static func run(tool: URL,
                            file: URL,
                            progress: @escaping @Sendable (FlashProgress) -> Void,
                            log: (@Sendable (String) -> Void)?) throws {
        progress(FlashProgress(step: .starting, fraction: 0))

        // The tool draws its progress bar on a terminal only, so it gets one. Without a terminal the
        // flash works just the same, but only the steps are known.
        let output = ChildOutput.makeTerminal() ?? ChildOutput.makePipe()
        defer { output.close() }

        let process = Process()
        process.executableURL = tool
        process.arguments = ["flash", file.standardizedFileURL.path]
        // The tool needs nothing from the environment. NO_COLOR keeps colour codes out of its log.
        process.environment = ["NO_COLOR": "1", "TERM": "xterm"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output.childEnd
        process.standardError = output.childEnd

        do {
            try process.run()
        } catch {
            throw FlashError.failed("The flashing tool could not be started: \(error.localizedDescription)")
        }
        output.launched()

        var parser = WchispOutputParser()
        var tail = ""
        func take(_ result: WchispOutputParser.Output) {
            for line in result.lines {
                log?(line + "\n")
                tail += line + "\n"
            }
            if tail.utf8.count > logLimit { tail = String(tail.suffix(logLimit)) }
            for step in result.progress { progress(step) }
        }

        var buffer = [UInt8](repeating: 0, count: 4096)
        var lastOutput = ProcessInfo.processInfo.systemUptime
        var timedOut = false
        while true {
            // Asked before reading: what the tool printed before it ended is then surely read.
            let running = process.isRunning
            let count = buffer.withUnsafeMutableBytes { read(output.readEnd, $0.baseAddress, $0.count) }
            if count > 0 {
                take(parser.feed(Data(buffer[0..<count])))
                lastOutput = ProcessInfo.processInfo.systemUptime
                continue
            }
            if count == 0 { break }
            let code = errno
            if code == EINTR { continue }
            if code != EAGAIN && code != EWOULDBLOCK { break }
            // Nothing to read right now.
            if !running { break }
            if ProcessInfo.processInfo.systemUptime - lastOutput > silenceLimit {
                timedOut = true
                break
            }
            usleep(20_000)
        }

        if timedOut { process.terminate() }
        process.waitUntilExit()
        take(parser.finish())

        if timedOut {
            throw FlashError.failed("The badge did not answer for two minutes.")
        }
        if process.terminationReason == .exit && process.terminationStatus == 0 {
            progress(FlashProgress(step: .restarting, fraction: 1))
            return
        }
        var failure = parser.failure()
        if failure == .failed("") {
            // The tool said nothing the parser knows. Show its last lines as they are.
            let last = tail.split(separator: "\n").suffix(3).joined(separator: " ")
            failure = .failed(last.isEmpty ? "The flashing tool stopped without saying why." : last)
        }
        throw failure
    }
}

/// Where the tool writes and the app reads: a pseudo-terminal if possible, else a pipe.
private struct ChildOutput {
    /// Read by the app. Does not block.
    let readEnd: Int32
    /// Handed to the tool as its standard output and standard error.
    let childEnd: FileHandle
    private let pipe: Pipe?

    static func makeTerminal() -> ChildOutput? {
        let primary = posix_openpt(O_RDWR | O_NOCTTY)
        guard primary >= 0 else { return nil }
        guard grantpt(primary) == 0, unlockpt(primary) == 0, let name = ptsname(primary) else {
            _ = Darwin.close(primary)
            return nil
        }
        let secondary = open(name, O_RDWR | O_NOCTTY)
        guard secondary >= 0 else {
            _ = Darwin.close(primary)
            return nil
        }
        // 80 columns, so that the bar has a width. TIOCSWINSZ is a macro Swift does not see: this is its value.
        var size = winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0)
        _ = ioctl(secondary, UInt(0x8008_7467), &size)
        // The tool must not inherit the app's end.
        _ = fcntl(primary, F_SETFD, FD_CLOEXEC)
        setNonBlocking(primary)
        return ChildOutput(readEnd: primary,
                           childEnd: FileHandle(fileDescriptor: secondary, closeOnDealloc: false),
                           pipe: nil)
    }

    static func makePipe() -> ChildOutput {
        let pipe = Pipe()
        setNonBlocking(pipe.fileHandleForReading.fileDescriptor)
        return ChildOutput(readEnd: pipe.fileHandleForReading.fileDescriptor,
                           childEnd: pipe.fileHandleForWriting,
                           pipe: pipe)
    }

    /// Call when the tool runs. The app's copy of a pipe's writing end is closed, so that the pipe ends
    /// with the tool. A terminal stays open on both ends until everything is read: macOS throws away what
    /// is still in a terminal when its last user closes it.
    func launched() {
        if let pipe {
            try? pipe.fileHandleForWriting.close()
        }
    }

    /// Call when the tool has ended and its output is read.
    func close() {
        if pipe == nil {
            _ = Darwin.close(childEnd.fileDescriptor)
            _ = Darwin.close(readEnd)
        }
        // A pipe closes its ends itself when it is released.
    }

    private static func setNonBlocking(_ descriptor: Int32) {
        let flags = fcntl(descriptor, F_GETFL)
        if flags >= 0 {
            _ = fcntl(descriptor, F_SETFL, flags | O_NONBLOCK)
        }
    }
}
