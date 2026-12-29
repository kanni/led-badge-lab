import Foundation

/// Reads what `wchisp flash` prints and turns it into progress, a clean log, and the cause of a failure.
///
/// wchisp 0.3.0 logs one line per step, "12:34:56 [INFO] Erasing...", and draws a progress bar while it
/// writes and while it verifies: blocks, then "1120/30720", redrawn in place with a carriage return and
/// "erase line". The bar is drawn on a terminal only. When a bar is finished, the next log line follows it
/// on the same line. A failure ends with "Error: ..." from the tool.
///
/// Feed it the output in pieces of any size. Lines it does not know are passed to the log and otherwise
/// ignored.
struct WchispOutputParser {
    struct Output: Equatable {
        var progress: [FlashProgress] = []
        /// Lines for the log, without escape sequences, time stamps and redraws of the bar.
        var lines: [String] = []
    }

    private(set) var step: FlashStep?
    private(set) var fraction: Double = 0
    /// True once the tool has talked to the chip. An error before that means there was no badge to talk to.
    private(set) var deviceOpened = false
    /// What followed "Error: ".
    private(set) var errorMessage: String?
    /// Lines after the error, such as its causes.
    private(set) var errorDetails: [String] = []
    /// The last line logged as an error. It often says more than the final "Error: " line.
    private(set) var lastErrorLog: String?
    private(set) var lastLine: String?

    /// The bytes since the last line end. A piece may end in the middle of a line, of an escape sequence or
    /// of a character, so nothing is looked at before its line is complete.
    private var pending: [UInt8] = []
    private static let longestLine = 64 * 1024

    init() {}

    mutating func feed(_ text: String) -> Output {
        feed(Data(text.utf8))
    }

    mutating func feed(_ data: Data) -> Output {
        var output = Output()
        for byte in data {
            if byte == 0x0A || byte == 0x0D {
                flush(into: &output)
            } else {
                pending.append(byte)
                if pending.count >= Self.longestLine { flush(into: &output) }
            }
        }
        return output
    }

    /// Call when the tool has ended: reads a last line that had no line end.
    mutating func finish() -> Output {
        var output = Output()
        flush(into: &output)
        return output
    }

    /// Why the flash failed, from what the tool printed. Call only when it did fail.
    func failure() -> FlashError {
        let texts = [errorMessage, lastErrorLog].compactMap { $0 } + errorDetails
        let all = texts.joined(separator: "\n")

        if all.contains("No WCH ISP USB device found") { return .badgeNotFound }
        if all.contains("Verify failed") || all.contains("verify response failed") { return .verifyFailed }

        // What libusb says when the device has gone or no longer answers.
        let gone = ["No such device", "Entity not found", "Input/Output Error", "Pipe error", "Operation timed out"]
        if gone.contains(where: { all.contains($0) }) {
            return deviceOpened ? .badgeLost : .badgeNotFound
        }

        var message = errorMessage ?? lastErrorLog ?? lastLine ?? ""
        if let error = errorMessage, let logged = lastErrorLog, logged != error {
            message = logged.hasPrefix(error) ? logged : "\(error) (\(logged))"
        }
        if let detail = errorDetails.last(where: { !$0.hasPrefix("Caused by") }), errorMessage != nil {
            message += ": \(detail)"
        }
        message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !message.isEmpty, !".!?".contains(message.last ?? " ") { message += "." }
        return .failed(message)
    }

    // MARK: - Lines

    private mutating func flush(into output: inout Output) {
        if pending.isEmpty { return }
        let raw = String(decoding: pending, as: UTF8.self)
        pending.removeAll(keepingCapacity: true)
        let text = Self.strippingEscapes(raw).trimmingCharacters(in: .whitespaces)
        if text.isEmpty { return }
        read(text, into: &output)
    }

    private mutating func read(_ text: String, into output: inout Output) {
        if let (level, message) = Self.logMessage(in: text) {
            output.lines.append("[\(level)] \(message)")
            lastLine = message
            if level == "ERROR" { lastErrorLog = message }
            if level == "INFO" { read(message: message, into: &output) }
            return
        }
        if let range = text.range(of: "Error: ") {
            let message = String(text[range.upperBound...])
            errorMessage = message
            errorDetails = []
            lastLine = message
            output.lines.append("Error: \(message)")
            return
        }
        if let (position, length) = Self.barCounts(in: text) {
            // A redraw of the bar. It moves the progress and stays out of the log.
            let share = Double(position) / Double(length)
            if step == .writing {
                advance(to: .writing,
                        FlashFractions.writeStart + (FlashFractions.verifyStart - FlashFractions.writeStart) * share,
                        into: &output)
            } else if step == .verifying {
                advance(to: .verifying,
                        FlashFractions.verifyStart + (FlashFractions.verifyEnd - FlashFractions.verifyStart) * share,
                        into: &output)
            }
            return
        }
        output.lines.append(text)
        lastLine = text
        if errorMessage != nil { errorDetails.append(text) }
    }

    /// The lines `wchisp flash` logs, in their order.
    private mutating func read(message: String, into output: inout Output) {
        if message.hasPrefix("Opening USB device") {
            advance(to: .starting, 0, into: &output)
        } else if message.hasPrefix("Chip: ") {
            deviceOpened = true
        } else if message.hasPrefix("Erasing...") {
            advance(to: .erasing, FlashFractions.eraseStart, into: &output)
        } else if message.hasPrefix("Erase done") {
            advance(to: .erasing, FlashFractions.writeStart, into: &output)
        } else if message.hasPrefix("Writing to code flash") {
            advance(to: .writing, FlashFractions.writeStart, into: &output)
        } else if message.hasPrefix("Code flash "), message.hasSuffix("bytes written") {
            advance(to: .writing, FlashFractions.verifyStart, into: &output)
        } else if message.hasPrefix("Verifying...") {
            advance(to: .verifying, FlashFractions.verifyStart, into: &output)
        } else if message.hasPrefix("Verify OK") {
            advance(to: .verifying, FlashFractions.verifyEnd, into: &output)
        } else if message.hasPrefix("Now reset device") {
            advance(to: .restarting, FlashFractions.restart, into: &output)
        } else if message.hasPrefix("Device reset") {
            advance(to: .restarting, 1, into: &output)
        }
    }

    /// Neither the step nor the fraction ever goes back.
    private mutating func advance(to newStep: FlashStep, _ newFraction: Double, into output: inout Output) {
        var next = newStep
        if let step, step.rawValue > next.rawValue { next = step }
        let value = max(fraction, min(1, max(0, newFraction)))
        if next == step, value == fraction { return }
        step = next
        fraction = value
        output.progress.append(FlashProgress(step: next, fraction: value))
    }

    // MARK: - Pure helpers

    /// "12:34:56 [INFO] Erasing..." gives ("INFO", "Erasing..."). The line may start with a finished bar.
    static func logMessage(in text: String) -> (level: String, message: String)? {
        var best: (range: Range<String.Index>, level: String)?
        for level in ["ERROR", "WARN", "INFO", "DEBUG", "TRACE"] {
            guard let range = text.range(of: "[\(level)]") else { continue }
            if let found = best, found.range.lowerBound <= range.lowerBound { continue }
            best = (range, level)
        }
        guard let best else { return nil }
        let message = text[best.range.upperBound...].trimmingCharacters(in: .whitespaces)
        return (best.level, message)
    }

    /// "████░░░░ 1120/30720" gives (1120, 30720). The counts must end the line and stand after a space
    /// or at its start.
    static func barCounts(in text: String) -> (position: Int, length: Int)? {
        guard let slash = text.lastIndex(of: "/") else { return nil }
        let after = text[text.index(after: slash)...]
        let before = text[..<slash]
        guard !after.isEmpty, after.count <= 12, after.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        var digits = ""
        var rest = before
        while let last = rest.last, last.isASCII, last.isNumber {
            digits.insert(last, at: digits.startIndex)
            rest = rest.dropLast()
        }
        guard !digits.isEmpty, digits.count <= 12 else { return nil }
        if let previous = rest.last, previous != " " { return nil }
        guard let position = Int(digits), let length = Int(after), length > 0, position <= length else { return nil }
        return (position, length)
    }

    /// Removes the escape sequences a terminal program prints: colours, "erase line", cursor moves.
    static func strippingEscapes(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        var iterator = text.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            guard scalar.value == 0x1B else {
                // Other control characters, such as a bell, are dropped. A tab stays.
                if scalar.value >= 0x20 && scalar.value != 0x7F || scalar.value == 0x09 { result.append(scalar) }
                continue
            }
            guard let kind = iterator.next() else { break }
            if kind == "[" {
                // Parameters, then one final character from "@" to "~".
                while let next = iterator.next() {
                    if next.value >= 0x40 && next.value <= 0x7E { break }
                }
            } else if kind == "]" {
                // Ends with a bell, or with escape and a backslash.
                while let next = iterator.next() {
                    if next.value == 0x07 { break }
                    if next.value == 0x1B {
                        _ = iterator.next()
                        break
                    }
                }
            }
            // Any other escape is two characters long, and both have been read.
        }
        return String(result)
    }
}
