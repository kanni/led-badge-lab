import Foundation

/// One message as the badge stores it: columns of LEDs, a speed from 1 to 8 and a display mode.
struct BadgeMessage {
    let columns: [UInt16]
    let speed: Int
    /// 0 scrolls to the left, 4 shows a fixed picture, 5 plays the frames as an animation.
    let mode: Int
    /// True if the columns are frames of 44 columns. Scrolling text is one long picture instead.
    var isFrames = true
}

struct ExportError: Error {
    let message: String
}

enum Export {
    private static func hex(_ byte: UInt8) -> String {
        let digits = Array("0123456789abcdef")
        return String([digits[Int(byte >> 4)], digits[Int(byte & 15)]])
    }

    static func blocks(_ message: BadgeMessage) -> [[UInt8]] {
        message.isFrames ? blocks(message.columns) : blocks(padded: message.columns)
    }

    /// Splits the columns into blocks of 8 columns, 11 bytes each. Every frame is padded from 44 to 48 columns.
    static func blocks(_ columns: [UInt16]) -> [[UInt8]] {
        var padded: [UInt16] = []
        padded.reserveCapacity(columns.count / Badge.width * 48 + 48)
        var i = 0
        while i < columns.count {
            padded.append(contentsOf: columns[i..<min(i + Badge.width, columns.count)])
            padded.append(contentsOf: [0, 0, 0, 0])
            i += Badge.width
        }
        return blocks(padded: padded)
    }

    private static func blocks(padded: [UInt16]) -> [[UInt8]] {
        var out: [[UInt8]] = []
        var i = 0
        while i < padded.count {
            var block: [UInt8] = []
            block.reserveCapacity(Badge.height)
            for row in 0..<Badge.height {
                var byte: UInt8 = 0
                for k in 0..<8 where i + k < padded.count && (padded[i + k] >> UInt16(row)) & 1 != 0 {
                    byte |= 128 >> UInt8(k)
                }
                block.append(byte)
            }
            out.append(block)
            i += 8
        }
        return out
    }

    /// The animation, followed by a still message that absorbs the garbling some badges add at the end.
    static func messages(_ frames: [Frame], speed: Int, still: Bool) -> [BadgeMessage] {
        guard let last = frames.last else { return [] }
        return [
            BadgeMessage(columns: frames.flatMap { $0 }, speed: speed, mode: still ? 4 : 5),
            BadgeMessage(columns: last + last + last + last, speed: speed, mode: 5)
        ]
    }

    static func messages(for design: Design, frames: [Frame]) -> [BadgeMessage] {
        if design.isText, let strip = TextPlan.of(design.x).strip {
            // The badge scrolls by itself. The guard message is dark, like the end of the scroll.
            return [
                BadgeMessage(columns: strip, speed: design.speed, mode: 0, isFrames: false),
                BadgeMessage(columns: [UInt16](repeating: 0, count: 4 * Badge.width), speed: design.speed, mode: 5)
            ]
        }
        return messages(frames, speed: design.speed, still: design.isStill)
    }

    /// One layer alone is sent as its design, so a scrolling text still scrolls on the badge itself.
    /// Several layers are an animation.
    static func messages(for composition: Composition, frames: [Frame]) -> [BadgeMessage] {
        if let only = composition.only { return messages(for: only, frames: frames) }
        return messages(frames, speed: composition.speed, still: composition.isStill)
    }

    /// The file format of the Badge Magic app, written exactly as the web version wrote it.
    static func badgeMagicJSON(_ messages: [BadgeMessage]) -> String {
        let parts = messages.map { m -> String in
            let text = blocks(m).map { "\"" + $0.map(hex).joined() + "\"" }.joined(separator: ",")
            let speed = hex(UInt8(truncatingIfNeeded: (m.speed - 1) << 4))
            let mode = hex(UInt8(truncatingIfNeeded: m.mode))
            return "{\"text\":[\(text)],\"flash\":false,\"marquee\":false,\"speed\":\"0x\(speed)\",\"mode\":\"0x\(mode)\",\"invert\":false}"
        }
        return "{\"messages\":[" + parts.joined(separator: ",") + "]}"
    }

    /// The bytes that go to the badge. Refuses anything over the size the badge can take.
    static func encode(_ messages: [BadgeMessage], date: Date = Date(), calendar: Calendar = .current) throws -> [UInt8] {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return try encode(messages, year: c.year ?? 2000, month: c.month ?? 1, day: c.day ?? 1,
                          hour: c.hour ?? 0, minute: c.minute ?? 0, second: c.second ?? 0)
    }

    static func encode(_ messages: [BadgeMessage], year: Int, month: Int, day: Int,
                       hour: Int, minute: Int, second: Int) throws -> [UInt8] {
        guard !messages.isEmpty, messages.count <= 8 else {
            throw ExportError(message: "The badge data is not valid, so nothing was sent.")
        }
        var header = [UInt8](repeating: 0, count: BadgePacket.headerSize)
        header.replaceSubrange(0..<4, with: Array("wang".utf8))
        var body: [UInt8] = []
        for (i, m) in messages.enumerated() {
            let b = blocks(m)
            header[8 + i] = UInt8(truncatingIfNeeded: (m.speed - 1) << 4 | m.mode)
            header[16 + 2 * i] = UInt8(truncatingIfNeeded: b.count >> 8)
            header[17 + 2 * i] = UInt8(truncatingIfNeeded: b.count & 255)
            for block in b { body.append(contentsOf: block) }
        }
        let stamp = [((year % 256) + 256) % 256, month, day, hour, minute, second]
        for (i, value) in stamp.enumerated() {
            header[38 + i] = UInt8(truncatingIfNeeded: value)
        }
        var bytes = header + body
        while bytes.count % BadgePacket.packetSize != 0 { bytes.append(0) }
        if let problem = BadgePacket.problem(with: bytes) {
            throw ExportError(message: problem)
        }
        return bytes
    }

    /// The animation as the lean firmware stores it: one clip, at the time per frame of the badge speed,
    /// with levels of brightness if `shades` has them. Nil if it has more frames than fit; a long scrolling
    /// text is then better sent the old way, where the badge scrolls it itself.
    static func container(for design: Design, frames: [Frame], shades: [Shades]?, room: Int = LeanBadge.room) throws -> [UInt8]? {
        try container(frames: frames, shades: shades, speed: design.speed, room: room)
    }

    static func container(for composition: Composition, frames: [Frame], shades: [Shades]?, room: Int = LeanBadge.room) throws -> [UInt8]? {
        try container(frames: frames, shades: shades, speed: composition.speed, room: room)
    }

    private static func container(frames: [Frame], shades: [Shades]?, speed: Int, room: Int) throws -> [UInt8]? {
        var clip = BadgeClip(frames: frames, shades: shades)
        // A still picture is one frame. How long it shows makes no difference; a long time lets the badge rest.
        clip.milliseconds = frames.count == 1 ? 1000 : LeanBadge.frameTime(speed: speed)
        if clip.count > LeanBadge.maxFrames(shaded: shades != nil, room: room) { return nil }
        guard let bytes = LeanBadge.container([clip]) else {
            throw ExportError(message: "The badge data is not valid, so nothing was sent.")
        }
        if let problem = LeanBadge.problem(with: bytes, room: room) {
            throw ExportError(message: problem)
        }
        return bytes
    }

    /// The code that the web badge editor takes under Import JSON.
    static func editorCode(for design: Design, frames: [Frame]) -> String {
        editorCode(messages(for: design, frames: frames).first, speed: design.speed)
    }

    static func editorCode(for composition: Composition, frames: [Frame]) -> String {
        editorCode(messages(for: composition, frames: frames).first, speed: composition.speed)
    }

    private static func editorCode(_ message: BadgeMessage?, speed: Int) -> String {
        guard let message = message else { return "" }
        let px = message.columns.map { String($0) }.joined(separator: ",")
        let json = "{\"m\":[{\"px\":[\(px)],\"mode\":\(message.mode),\"speed\":\(speed),\"flash\":false,\"border\":false}],\"i\":0,\"c\":\"#ff3b30\"}"
        return "BADGE1:" + Data(json.utf8).base64EncodedString()
    }

    /// A file name made of letters, digits, spaces, dashes and underscores.
    static func fileName(_ name: String) -> String {
        var kept = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            let isWord: Bool
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber:
                isWord = true
            default:
                isWord = scalar == " " || scalar == "_" || scalar == "-"
            }
            if isWord { kept.append(scalar) }
        }
        var text = String(kept)
        // Badge Magic treats "data_" in a name as its own marker.
        while let range = text.range(of: "data_", options: .caseInsensitive) {
            text.replaceSubrange(range, with: "data ")
        }
        text = text.trimmingCharacters(in: .whitespaces)
        return (text.isEmpty ? "Function" : text) + ".json"
    }
}
