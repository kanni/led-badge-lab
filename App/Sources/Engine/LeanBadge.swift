import Foundation

/// Which firmware the badge runs. The lean firmware takes longer animations, 16 levels of brightness
/// for each LED, and frames sent live. The original takes on and off, and 8192 bytes.
enum Firmware: String, CaseIterable {
    case original
    case lean
}

/// The brightness of every LED of one frame: 44 columns of 11 levels from 0 (off) to 15 (fully on),
/// column after column from the left, each from the top.
typealias Shades = [UInt8]

enum Shade {
    static let count = Badge.width * Badge.height
    static let full: UInt8 = 15
    static let dark = Shades(repeating: 0, count: count)

    /// How bright a screen draws each level so that it looks as it does on the badge, 0 to 1.
    /// The light of the badge follows (level / 15) ^ 2.6; a screen adds a gamma of about 2.2 itself.
    static let screen: [Double] = (0...15).map { pow(Double($0) / 15, 2.6 / 2.2) }

    /// The level whose light on the badge comes closest to a grey of a picture, 0 to 1.
    /// A picture holds greys with a gamma of 2.2.
    static func level(forGrey grey: Double) -> Double {
        15 * pow(min(max(grey, 0), 1), 2.2 / 2.6)
    }

    /// On and off as levels.
    static func of(_ frame: Frame) -> Shades {
        var out = dark
        for x in 0..<min(Badge.width, frame.count) {
            for y in 0..<Badge.height where (frame[x] >> UInt16(y)) & 1 != 0 {
                out[x * Badge.height + y] = full
            }
        }
        return out
    }

    /// The upper half of the levels as on, for everything that only knows on and off.
    static func frame(_ shades: Shades) -> Frame {
        var out = Frame(repeating: 0, count: Badge.width)
        guard shades.count >= count else { return out }
        for x in 0..<Badge.width {
            var column: UInt16 = 0
            for y in 0..<Badge.height where shades[x * Badge.height + y] >= 8 {
                column |= 1 << UInt16(y)
            }
            out[x] = column
        }
        return out
    }

    /// True if every LED is off or fully on.
    static func isPlain(_ shades: Shades) -> Bool {
        !shades.contains { $0 != 0 && $0 != full }
    }
}

/// One run of frames in a container, all with the same time and the same kind of frame.
struct BadgeClip {
    /// On and off. Used when `shades` is nil.
    var frames: [Frame] = []
    /// Levels. When set, the clip is stored with 4 bits for each LED.
    var shades: [Shades]?
    var milliseconds = 167
    var plays = 1

    var count: Int { shades?.count ?? frames.count }
    var bits: Int { shades == nil ? 1 : 4 }
}

/// What the lean firmware says about itself after connecting.
struct BadgeAbilities: Equatable {
    var version = 1
    var levels = 16
    /// The largest write, command byte included.
    var largestWrite = 93
    var room = LeanBadge.room
    var build = ""

    /// Reads the answer to command 10. Nil for anything else, such as the single FF of another firmware.
    init?(answer: [UInt8]) {
        guard answer.count >= 10, answer[0] == LeanBadge.Command.abilities, answer[1] == 0, answer[2] >= 1 else { return nil }
        version = Int(answer[2])
        levels = Int(answer[3])
        largestWrite = Int(answer[4]) | Int(answer[5]) << 8
        room = Int(answer[6]) | Int(answer[7]) << 8 | Int(answer[8]) << 16 | Int(answer[9]) << 24
        build = String(decoding: answer.dropFirst(10).prefix(8).filter { $0 >= 32 && $0 < 127 }, as: UTF8.self)
        guard largestWrite >= 8, room >= LeanBadge.headerSize + LeanBadge.plainFrameSize else { return nil }
    }

    init() {}
}

/// The upload and the live mode of the lean firmware, to the byte as its PROTOCOL.md has them.
enum LeanBadge {
    enum Command {
        static let live: UInt8 = 0x02
        static let plainFrame: UInt8 = 0x03
        static let shadedColumns: UInt8 = 0x04
        static let abilities: UInt8 = 0x10
        static let begin: UInt8 = 0x11
        static let data: UInt8 = 0x12
        static let commit: UInt8 = 0x13
        static let abort: UInt8 = 0x14
    }

    /// The bytes the badge stores, unless it says otherwise.
    static let room = 122_864
    static let plainFrameSize = 88
    static let shadedFrameSize = 264
    /// A container with one clip: 8 bytes, one entry of 12.
    static let headerSize = 20
    /// Milliseconds for one frame at the badge speeds 1 to 8.
    static let frameTimes = [333, 308, 200, 167, 143, 89, 53, 27]

    static func frameTime(speed: Int) -> Int {
        frameTimes[min(max(speed, 1), 8) - 1]
    }

    /// How many frames of one clip fit.
    static func maxFrames(shaded: Bool, room: Int = LeanBadge.room) -> Int {
        max((room - headerSize) / (shaded ? shadedFrameSize : plainFrameSize), 1)
    }

    static func status(_ code: UInt8) -> String {
        switch code {
        case 0: return "done"
        case 1: return "The badge did not accept the animation."
        case 2: return "This is too large for the badge. Use fewer frames."
        case 3: return "Part of the animation did not arrive. Send it again."
        case 4: return "The animation arrived damaged. Send it again."
        case 5: return "The badge could not store the animation. Send it again."
        default: return "The badge answered with something this app does not know."
        }
    }

    // MARK: Frames

    /// 44 columns of 2 bytes, low byte first, bit 0 the top row.
    static func bytes(_ frame: Frame) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: plainFrameSize)
        for x in 0..<min(Badge.width, frame.count) {
            let column = frame[x] & Badge.allRows
            out[2 * x] = UInt8(column & 255)
            out[2 * x + 1] = UInt8(column >> 8)
        }
        return out
    }

    /// 44 columns of 6 bytes: two rows in each byte, the upper row in the low 4 bits.
    static func bytes(_ shades: Shades) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: shadedFrameSize)
        guard shades.count >= Shade.count else { return out }
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let level = min(shades[x * Badge.height + y], Shade.full)
                out[6 * x + y / 2] |= y % 2 == 0 ? level : level << 4
            }
        }
        return out
    }

    // MARK: The container

    /// "LBA1", the clips, and their frames from a multiple of 4 on. Nil if there is nothing to play
    /// or a value does not fit its field.
    static func container(_ clips: [BadgeClip]) -> [UInt8]? {
        guard !clips.isEmpty, clips.count <= 16 else { return nil }
        var head: [UInt8] = Array("LBA1".utf8) + [1, UInt8(clips.count), 0, 0]
        let first = (8 + 12 * clips.count + 3) & ~3
        var body: [UInt8] = []
        for clip in clips {
            guard clip.count >= 1, clip.count <= 65535,
                  clip.milliseconds >= 1, clip.milliseconds <= 65535,
                  clip.plays >= 0, clip.plays <= 255 else { return nil }
            head += little(first + body.count, 4) + little(clip.count, 2) + little(clip.milliseconds, 2)
            head += [UInt8(clip.bits), UInt8(clip.plays), 0, 0]
            if let shades = clip.shades {
                for one in shades { body += bytes(one) }
            } else {
                for one in clip.frames { body += bytes(one) }
            }
        }
        while head.count % 4 != 0 { head.append(0) }
        return head + body
    }

    static func little(_ value: Int, _ size: Int) -> [UInt8] {
        (0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
    }

    private static let crcTable: [UInt32] = (0..<256).map { n in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    /// The CRC-32 of zlib and PNG.
    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for byte in bytes { c = crcTable[Int((c ^ UInt32(byte)) & 255)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }

    /// Nil if the container may be sent, or a message for the user if it may not.
    static func problem(with container: [UInt8], room: Int = LeanBadge.room) -> String? {
        if container.count > room { return status(2) }
        let invalid = "The badge data is not valid, so nothing was sent."
        guard container.count >= headerSize + plainFrameSize,
              Array(container[0..<5]) == Array("LBA1".utf8) + [1] else { return invalid }
        let clips = Int(container[5])
        guard clips >= 1, clips <= 16, container.count >= 8 + 12 * clips else { return invalid }
        var end = 0
        for i in 0..<clips {
            let at = 8 + 12 * i
            func number(_ offset: Int, _ size: Int) -> Int {
                (0..<size).reduce(0) { $0 | Int(container[at + offset + $1]) << (8 * $1) }
            }
            let start = number(0, 4), count = number(4, 2), time = number(6, 2), bits = number(8, 1)
            guard start % 4 == 0, start >= 8 + 12 * clips, count >= 1, time >= 1, bits == 1 || bits == 4 else { return invalid }
            end = max(end, start + count * (bits == 1 ? plainFrameSize : shadedFrameSize))
        }
        return end == container.count ? nil : invalid
    }

    // MARK: The upload

    static func begin(_ container: [UInt8]) -> [UInt8] {
        [Command.begin] + little(container.count, 4) + little(Int(crc32(container)), 4)
    }

    /// The data writes of a container, each at most `largestWrite` bytes with its 5 bytes of command and offset.
    static func dataWrites(_ container: [UInt8], largestWrite: Int) -> [[UInt8]] {
        let step = max(largestWrite - 5, 1)
        return stride(from: 0, to: container.count, by: step).map { start in
            [Command.data] + little(start, 4) + Array(container[start..<min(start + step, container.count)])
        }
    }

    // MARK: Live

    static let enterLive: [UInt8] = [Command.live, 0]
    static let leaveLive: [UInt8] = [Command.live, 1]

    /// The writes that show one frame in live mode. On and off goes in one write where it fits;
    /// levels go column by column from the left, as many columns as a write holds.
    static func liveWrites(_ shades: Shades, largestWrite: Int) -> [[UInt8]] {
        if largestWrite > plainFrameSize && Shade.isPlain(shades) {
            return [[Command.plainFrame] + bytes(Shade.frame(shades))]
        }
        let all = bytes(shades)
        let columns = min(max((largestWrite - 2) / 6, 1), Badge.width)
        return stride(from: 0, to: Badge.width, by: columns).map { first in
            let last = min(first + columns, Badge.width)
            return [Command.shadedColumns, UInt8(first)] + Array(all[(6 * first)..<(6 * last)])
        }
    }
}
