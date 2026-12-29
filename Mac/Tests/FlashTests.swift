import XCTest
@testable import LEDBadgeFlasher

/// What wchisp 0.3.0 prints on a terminal, put together from its messages and from the bytes its
/// progress bar was seen to draw.
private enum Transcript {
    static let size = 30720
    static let erase = "\r\u{1B}[2K"

    /// One drawing of the bar, 80 columns wide.
    static func bar(_ position: Int, of length: Int = size) -> String {
        let counts = " \(position)/\(length)"
        let width = 80 - counts.count
        let filled = width * position / length
        return String(repeating: "█", count: filled) + String(repeating: "░", count: width - filled) + counts
    }

    /// The bar from its first drawing to the given position, each redraw erasing the one before.
    static func bars(upTo end: Int, step: Int = 1288) -> String {
        var positions = Array(stride(from: 56, to: end, by: step))
        positions.append(end)
        return positions.map { bar($0) }.joined(separator: erase)
    }

    static let opening = "12:00:01 [INFO] Opening USB device #0\r\n"

    static let info = """
    12:00:01 [INFO] Chip: CH582[0x8216] (Code Flash: 448KiB, Data EEPROM: 32KiB)\r
    12:00:01 [INFO] Chip UID: CE-86-25-5A-04-DC-F7-BC\r
    12:00:01 [INFO] BTVER(bootloader ver): 02.40\r
    12:00:01 [INFO] Current config registers: ffffffffffffffff450fff4f00020400ce86255a04dcf7bc\r
    RESERVED: 0xFFFFFFFF\r
    WPROTECT: 0xFFFFFFFF\r
      [0:0]   NO_KEY_SERIAL_DOWNLOAD 0x1 (0b1)\r
        `- Enable\r
      [1:1]   DOWNLOAD_CFG 0x1 (0b1)\r
        `- PB22(Default set)\r
    USER_CFG: 0x4FFF0F45\r
      [2:0]   RESERVED 0x5 (0b101)\r
        `- Default\r
      [3:3]   CFG_RESET_EN 0x0 (0b0)\r
        `- Disable\r
      [31:28] VALID_SIG 0x4 (0b100)\r
        `- Valid\r
    12:00:01 [INFO] Read /Users/me/Downloads/led-badge-lean-usb-c.bin as Binary format\r
    12:00:01 [INFO] Firmware size: 30720\r

    """

    static let erasing = """
    12:00:01 [INFO] Erasing...\r
    12:00:01 [INFO] Erased 31 code flash sectors\r
    12:00:02 [INFO] Erase done\r

    """

    static let writing = "12:00:02 [INFO] Writing to code flash...\r\n"
    /// The finished bar has no line end: the next line of the log follows it directly.
    static let written = bars(upTo: size) + "12:00:09 [INFO] Code flash 30720 bytes written\r\n"
    static let verifying = "12:00:10 [INFO] Verifying...\r\n"
    static let verified = bars(upTo: size) + "12:00:12 [INFO] Verify OK\r\n"
    static let reset = """
    12:00:12 [INFO] Now reset device and skip any communication errors\r
    12:00:12 [INFO] Device reset\r

    """

    static let success = opening + info + erasing + writing + written + verifying + verified + reset

    static let noDevice = opening
        + "Error: No WCH ISP USB device found(4348:55e0 or 1a86:55e0 device not found at index #0)\r\n"

    /// A bar that is given up is erased before the error is printed.
    static let verifyFailure = opening + info + erasing + writing + written + verifying
        + bars(upTo: 11648) + erase + "Error: Verify failed, mismatch\r\n"

    static let lostWhileWriting = opening + info + erasing + writing
        + bars(upTo: 11648) + erase + "Error: No such device (it may have been disconnected)\r\n"

    static let cannotOpen = opening
        + "12:00:01 [ERROR] Failed to open USB device: Access denied (insufficient permissions)\r\n"
        + "Error: Failed to open USB device\r\n"
}

final class WchispOutputTests: XCTestCase {
    /// Feeds a whole transcript in pieces of the given size and returns everything that came out.
    private func run(_ transcript: String, pieces: Int? = nil) -> (parser: WchispOutputParser, output: WchispOutputParser.Output) {
        var parser = WchispOutputParser()
        var all = WchispOutputParser.Output()
        func take(_ output: WchispOutputParser.Output) {
            all.progress += output.progress
            all.lines += output.lines
        }
        let data = Data(transcript.utf8)
        if let pieces {
            var start = 0
            while start < data.count {
                let end = min(start + pieces, data.count)
                take(parser.feed(data.subdata(in: start..<end)))
                start = end
            }
        } else {
            take(parser.feed(transcript))
        }
        take(parser.finish())
        return (parser, all)
    }

    private func steps(_ output: WchispOutputParser.Output) -> [FlashStep] {
        var steps: [FlashStep] = []
        for progress in output.progress where steps.last != progress.step {
            steps.append(progress.step)
        }
        return steps
    }

    func testASuccessfulFlashGoesThroughEveryStep() {
        let (parser, output) = run(Transcript.success)
        XCTAssertEqual(steps(output), [.starting, .erasing, .writing, .verifying, .restarting])
        XCTAssertEqual(output.progress.first, FlashProgress(step: .starting, fraction: 0))
        XCTAssertEqual(output.progress.last, FlashProgress(step: .restarting, fraction: 1))
        XCTAssertTrue(parser.deviceOpened)
        XCTAssertNil(parser.errorMessage)
    }

    func testTheFractionNeverGoesBack() {
        for transcript in [Transcript.success, Transcript.verifyFailure, Transcript.lostWhileWriting] {
            let (_, output) = run(transcript)
            var last = 0.0
            for progress in output.progress {
                guard let fraction = progress.fraction else { return XCTFail("no fraction") }
                XCTAssertGreaterThanOrEqual(fraction, last)
                XCTAssertLessThanOrEqual(fraction, 1)
                last = fraction
            }
        }
    }

    func testTheBarMovesTheFractionWhileWritingAndVerifying() {
        let (_, output) = run(Transcript.success)
        let writing = output.progress.filter { $0.step == .writing }.compactMap { $0.fraction }
        let verifying = output.progress.filter { $0.step == .verifying }.compactMap { $0.fraction }
        // Many steps between the ends, not only the ends.
        XCTAssertGreaterThan(writing.count, 10)
        XCTAssertGreaterThan(verifying.count, 10)
        XCTAssertEqual(writing.first ?? -1, FlashFractions.writeStart, accuracy: 0.01)
        XCTAssertEqual(writing.last ?? -1, FlashFractions.verifyStart, accuracy: 0.0001)
        XCTAssertEqual(verifying.last ?? -1, FlashFractions.verifyEnd, accuracy: 0.0001)
    }

    func testThePiecesMayEndAnywhere() {
        let whole = run(Transcript.success).output
        // 1 and 7 cut through the three bytes of a block of the bar and through the escape sequences.
        for pieces in [1, 7, 64, 1000] {
            XCTAssertEqual(run(Transcript.success, pieces: pieces).output, whole, "pieces of \(pieces)")
        }
    }

    func testTheLogHasNoBarAndNoEscapes() {
        let (_, output) = run(Transcript.success)
        for line in output.lines {
            XCTAssertFalse(line.contains("\u{1B}"), line)
            XCTAssertFalse(line.contains("█") || line.contains("░"), line)
        }
        XCTAssertTrue(output.lines.contains("[INFO] Erasing..."))
        XCTAssertTrue(output.lines.contains("[INFO] Code flash 30720 bytes written"))
        XCTAssertTrue(output.lines.contains("USER_CFG: 0x4FFF0F45"))
        XCTAssertEqual(output.lines.last, "[INFO] Device reset")
    }

    func testNoDevice() {
        let (parser, output) = run(Transcript.noDevice)
        XCTAssertEqual(parser.failure(), .badgeNotFound)
        XCTAssertEqual(steps(output), [.starting])
        XCTAssertFalse(parser.deviceOpened)
    }

    func testVerifyFailure() {
        let (parser, output) = run(Transcript.verifyFailure)
        XCTAssertEqual(parser.failure(), .verifyFailed)
        XCTAssertEqual(steps(output).last, .verifying)
        XCTAssertEqual(parser.errorMessage, "Verify failed, mismatch")
        XCTAssertEqual(run(Transcript.verifyFailure, pieces: 5).parser.failure(), .verifyFailed)
    }

    func testABadgeThatGoesAwayIsLostOnlyOnceItWasThere() {
        let (parser, output) = run(Transcript.lostWhileWriting)
        XCTAssertEqual(parser.failure(), .badgeLost)
        XCTAssertEqual(steps(output).last, .writing)

        let early = run(Transcript.opening + "Error: No such device (it may have been disconnected)\r\n").parser
        XCTAssertEqual(early.failure(), .badgeNotFound)

        for message in ["Input/Output Error", "Pipe error", "Operation timed out"] {
            let lost = run(Transcript.opening + Transcript.info + "Error: \(message)\r\n").parser
            XCTAssertEqual(lost.failure(), .badgeLost, message)
        }
    }

    func testOtherFailuresShowWhatTheToolSaid() {
        XCTAssertEqual(run(Transcript.cannotOpen).parser.failure(),
                       .failed("Failed to open USB device: Access denied (insufficient permissions)."))
        XCTAssertEqual(run(Transcript.opening + Transcript.info + "Error: erase failed\r\n").parser.failure(),
                       .failed("erase failed."))
        XCTAssertEqual(run("Error: isp_key failed\r\n\r\nCaused by:\r\n    something below\r\n").parser.failure(),
                       .failed("isp_key failed: something below."))
        // Nothing at all: an empty message, which the flasher replaces.
        XCTAssertEqual(run("").parser.failure(), .failed(""))
    }

    func testColoursAreRemoved() {
        let coloured = "12:00:01 \u{1B}[0m\u{1B}[34m[INFO] \u{1B}[0mErasing...\r\n"
        let (_, output) = run(coloured)
        XCTAssertEqual(output.lines, ["[INFO] Erasing..."])
        XCTAssertEqual(output.progress, [FlashProgress(step: .erasing, fraction: FlashFractions.eraseStart)])

        XCTAssertEqual(WchispOutputParser.strippingEscapes("\u{1B}[2Kabc\u{1B}[1;31mdef\u{1B}[0m"), "abcdef")
        XCTAssertEqual(WchispOutputParser.strippingEscapes("a\u{1B}]0;title\u{07}b\u{1B}7c"), "abc")
        // Cut off in the middle of a sequence.
        XCTAssertEqual(WchispOutputParser.strippingEscapes("abc\u{1B}"), "abc")
        XCTAssertEqual(WchispOutputParser.strippingEscapes("abc\u{1B}[1;3"), "abc")
    }

    func testUnknownOutputIsIgnored() {
        let (parser, output) = run("hello\r\n\r\n\n✨ 12/\r\n1/2/x\r\n12:00:01 [INFO] Something new 3/4\r\n\u{1B}[")
        XCTAssertEqual(output.progress, [])
        XCTAssertEqual(output.lines, ["hello", "✨ 12/", "1/2/x", "[INFO] Something new 3/4"])
        XCTAssertNil(parser.step)
    }

    func testABarOutsideWritingAndVerifyingMovesNothing() {
        let (_, output) = run(Transcript.opening + Transcript.bar(560) + "\r")
        XCTAssertEqual(output.progress, [FlashProgress(step: .starting, fraction: 0)])
        XCTAssertEqual(output.lines, ["[INFO] Opening USB device #0"])
    }

    func testTheLastLineNeedsNoLineEnd() {
        var parser = WchispOutputParser()
        XCTAssertEqual(parser.feed("Error: Verify failed, mis").lines, [])
        XCTAssertEqual(parser.feed("match").lines, [])
        XCTAssertEqual(parser.finish().lines, ["Error: Verify failed, mismatch"])
        XCTAssertEqual(parser.failure(), .verifyFailed)
    }

    func testBarCounts() {
        let counts = WchispOutputParser.barCounts(in: Transcript.bar(1120))
        XCTAssertEqual(counts?.position, 1120)
        XCTAssertEqual(counts?.length, 30720)
        XCTAssertEqual(WchispOutputParser.barCounts(in: "3/4")?.position, 3)
        XCTAssertEqual(WchispOutputParser.barCounts(in: Transcript.bar(30720))?.position, 30720)

        for text in ["", "/", "12/", "/12", "7/3", "5/0", "a1/2", "USER_CFG: 0x4FFF0F45",
                     Transcript.bar(30720) + "12:00:09 [INFO] Code flash 30720 bytes written",
                     "1/99999999999999999999999"] {
            XCTAssertNil(WchispOutputParser.barCounts(in: text), text)
        }
    }

    func testLogMessage() {
        let plain = WchispOutputParser.logMessage(in: "12:00:01 [INFO] Erasing...")
        XCTAssertEqual(plain?.level, "INFO")
        XCTAssertEqual(plain?.message, "Erasing...")

        let afterBar = WchispOutputParser.logMessage(in: Transcript.bar(30720) + "12:00:12 [INFO] Verify OK")
        XCTAssertEqual(afterBar?.message, "Verify OK")

        let warning = WchispOutputParser.logMessage(in: "12:00:01 [WARN] WRP register: [INFO] x")
        XCTAssertEqual(warning?.level, "WARN")
        XCTAssertNil(WchispOutputParser.logMessage(in: "USER_CFG: 0x4FFF0F45"))
    }
}

final class FirmwareFileTests: XCTestCase {
    private let binary = Data([0x6F, 0x00, 0x00, 0x05, 0xFF, 0x80, 0x00, 0x13])

    private func error(name: String, data: Data) -> FirmwareFileError? {
        do {
            try FirmwareFile.check(name: name, data: data)
            return nil
        } catch {
            return error as? FirmwareFileError
        }
    }

    func testAPlainBinaryPasses() {
        XCTAssertNil(error(name: "led-badge-lean-usb-c.bin", data: binary))
        XCTAssertNil(error(name: "FIRMWARE.BIN", data: binary))
        XCTAssertNil(error(name: "full.bin", data: Data(count: 448 * 1024)))
    }

    func testOtherFilesOfARelease() {
        XCTAssertEqual(error(name: "led-badge-lean-usb-c.elf", data: binary), .notBinary("elf"))
        XCTAssertEqual(error(name: "led-badge-lean-usb-c.bin.sha256", data: binary), .notBinary("sha256"))
        XCTAssertEqual(error(name: "firmware", data: binary), .notBinary(""))
        XCTAssertEqual(error(name: "firmware.BIN.zip", data: binary), .notBinary("zip"))
    }

    func testEmptyAndTooLarge() {
        XCTAssertEqual(error(name: "a.bin", data: Data()), .empty)
        XCTAssertEqual(error(name: "a.bin", data: Data(count: 458753)), .tooLarge(458753))
        XCTAssertEqual(FirmwareFile.maximumSize, 458752)
    }

    func testFilesTheToolWouldNotTakeAsBinary() {
        // An ELF file and a text of hex digits, both named .bin.
        XCTAssertEqual(error(name: "a.bin", data: Data([0x7F, 0x45, 0x4C, 0x46, 0x01, 0x01])), .notBinary("elf"))
        XCTAssertEqual(error(name: "a.bin", data: Data(":10000000DEADBEEF\r\n".utf8)), .notBinary("hex"))
        XCTAssertEqual(error(name: "a.bin", data: Data("abc".utf8)), .notBinary("hex"))
    }

    func testBoardGuess() {
        XCTAssertEqual(BadgeBoard.guess(fromFileName: "led-badge-lean-usb-c.bin"), .usbC)
        XCTAssertEqual(BadgeBoard.guess(fromFileName: "led-badge-lean-micro-usb.bin"), .microUSB)
        XCTAssertEqual(BadgeBoard.guess(fromFileName: "Badge_Micro_USB_v2.BIN"), .microUSB)
        XCTAssertEqual(BadgeBoard.guess(fromFileName: "badge-microusb.bin"), .microUSB)
        XCTAssertEqual(BadgeBoard.guess(fromFileName: "badge_usb_c.bin"), .usbC)
        XCTAssertEqual(BadgeBoard.guess(fromFileName: "BadgeUSBC.bin"), .usbC)
        XCTAssertNil(BadgeBoard.guess(fromFileName: "badgemagic-ch582.bin"))
        XCTAssertEqual(BadgeBoard.usbC.name, "USB-C")
        XCTAssertEqual(BadgeBoard.microUSB.name, "Micro USB")
    }

    func testSHA256() {
        XCTAssertEqual(FirmwareFile.sha256(of: Data("abc".utf8)),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testLoad() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let url = folder.appendingPathComponent("led-badge-lean-micro-usb.bin")
        try binary.write(to: url)
        let file = try FirmwareFile.load(url)
        XCTAssertEqual(file.url, url)
        XCTAssertEqual(file.name, "led-badge-lean-micro-usb.bin")
        XCTAssertEqual(file.size, 8)
        XCTAssertEqual(file.sha256, FirmwareFile.sha256(of: binary))
        XCTAssertEqual(file.sha256.count, 64)
        XCTAssertEqual(file.board, .microUSB)

        func loadError(_ url: URL) -> FirmwareFileError? {
            do {
                _ = try FirmwareFile.load(url)
                return nil
            } catch {
                return error as? FirmwareFileError
            }
        }
        XCTAssertEqual(loadError(folder.appendingPathComponent("missing.bin")), .unreadable)

        let directory = folder.appendingPathComponent("folder.bin")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        XCTAssertEqual(loadError(directory), .unreadable)

        let elf = folder.appendingPathComponent("led-badge-lean-usb-c.elf")
        try binary.write(to: elf)
        XCTAssertEqual(loadError(elf), .notBinary("elf"))

        let empty = folder.appendingPathComponent("empty.bin")
        try Data().write(to: empty)
        XCTAssertEqual(loadError(empty), .empty)

        let large = folder.appendingPathComponent("large.bin")
        try Data(count: 500_000).write(to: large)
        XCTAssertEqual(loadError(large), .tooLarge(500_000))
    }
}

final class FlashErrorTests: XCTestCase {
    func testEveryErrorSaysSomething() {
        let flash: [FlashError] = [.toolMissing, .badgeNotFound, .badgeLost, .verifyFailed, .failed("erase failed."), .failed("")]
        for error in flash {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty, "\(error)")
        }
        XCTAssertEqual(FlashError.failed("erase failed.").errorDescription?.contains("erase failed."), true)

        let file: [FirmwareFileError] = [.unreadable, .empty, .tooLarge(500_000), .notBinary("elf"), .notBinary("")]
        for error in file {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty, "\(error)")
        }
        XCTAssertEqual(FirmwareFileError.notBinary("elf").errorDescription?.contains(".bin"), true)
        XCTAssertEqual(FirmwareFileError.tooLarge(1).errorDescription?.contains("448 KiB"), true)
    }

    func testTheStepsOfTheFractionAreInOrder() {
        let marks = [0, FlashFractions.eraseStart, FlashFractions.writeStart, FlashFractions.verifyStart,
                     FlashFractions.verifyEnd, FlashFractions.restart, 1]
        XCTAssertEqual(marks, marks.sorted())
    }
}

final class BadgeConnectionTests: XCTestCase {
    func testTheVersionComesFromTheSerialNumber() {
        XCTAssertEqual(BadgeConnection.version(fromSerialNumber: "lean 3f9c2ab."), "3f9c2ab.")
        XCTAssertEqual(BadgeConnection.version(fromSerialNumber: "lean 3f9c2ab+"), "3f9c2ab+")
        XCTAssertEqual(BadgeConnection.version(fromSerialNumber: " 0123456789 "), "0123456789")
        XCTAssertNil(BadgeConnection.version(fromSerialNumber: "lean "))
        XCTAssertNil(BadgeConnection.version(fromSerialNumber: ""))
        XCTAssertNil(BadgeConnection.version(fromSerialNumber: nil))
    }
}

final class PreviewFlasherTests: XCTestCase {
    private final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [FlashProgress] = []

        func add(_ value: FlashProgress) {
            lock.lock()
            values.append(value)
            lock.unlock()
        }

        var all: [FlashProgress] {
            lock.lock()
            defer { lock.unlock() }
            return values
        }
    }

    func testThePreviewRunsToTheEnd() async throws {
        let collector = Collector()
        try await PreviewFlasher().flash(URL(fileURLWithPath: "/dev/null")) { collector.add($0) }
        let all = collector.all
        XCTAssertEqual(all.first?.step, .starting)
        XCTAssertEqual(all.last, FlashProgress(step: .restarting, fraction: 1))
        XCTAssertEqual(all.compactMap { $0.fraction }, all.compactMap { $0.fraction }.sorted())
        XCTAssertEqual(Set(all.map { $0.step }).count, 5)
    }
}
