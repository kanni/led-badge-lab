import Foundation

/// The safety checks for data on its way to the badge. Nothing is sent unless these pass.
enum BadgePacket {
    /// Hard limit. A larger upload can permanently damage the badge. Do not raise it.
    static let maxBytes = 8192
    static let minBytes = 80
    static let packetSize = 16
    static let headerSize = 64

    /// Returns nil if the data may be sent, or a message for the user if it may not.
    static func problem(with bytes: [UInt8]) -> String? {
        if bytes.count > maxBytes {
            return "This is too large for the badge. Use fewer frames."
        }
        let invalid = "The badge data is not valid, so nothing was sent."
        guard bytes.count >= minBytes,
              bytes.count % packetSize == 0,
              Array(bytes[0..<4]) == Array("wang".utf8) else {
            return invalid
        }
        // The header holds the number of 11 byte blocks in each of 8 messages, high byte first.
        // Together they must account for exactly the bytes that follow.
        var blocks = 0
        for i in 0..<8 {
            blocks += Int(bytes[16 + 2 * i]) * 256 + Int(bytes[17 + 2 * i])
        }
        let used = headerSize + blocks * 11
        let padded = (used + packetSize - 1) / packetSize * packetSize
        return padded == bytes.count ? nil : invalid
    }

    static func packets(from bytes: [UInt8]) -> [Data] {
        stride(from: 0, to: bytes.count, by: packetSize).map { start in
            Data(bytes[start..<min(start + packetSize, bytes.count)])
        }
    }
}
