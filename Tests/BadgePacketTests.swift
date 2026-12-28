import XCTest

final class BadgePacketTests: XCTestCase {
    /// A still image exactly as the web page encodes it.
    private let still = "d2FuZwAAAAA0NQAAAAAAAAAGABgAAAAAAAAAAAAAAAAAAAAAAADqAQIDBAUAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIGBgYCAAAAAAAMHB4eHhwMAAAABg8PDw8PDw8GAAAAAwMHBwcDAwAAAAAAhIaGhoQAAAAAAAAAAAAAAAAAAAAAAAIGBgYCAAAAAAAMHB4eHhwMAAAABg8PDw8PDw8GAAAAAwMHBwcDAwAAAAAAhIaGhoQAAAAAAAAAAAAAAAAAAAAAAAIGBgYCAAAAAAAMHB4eHhwMAAAABg8PDw8PDw8GAAAAAwMHBwcDAwAAAAAAhIaGhoQAAAAAAAAAAAAAAAAAAAAAAAIGBgYCAAAAAAAMHB4eHhwMAAAABg8PDw8PDw8GAAAAAwMHBwcDAwAAAAAAhIaGhoQAAAAAAAAAAAAAAAAAAAAAAAIGBgYCAAAAAAAMHB4eHhwMAAAABg8PDw8PDw8GAAAAAwMHBwcDAwAAAAAAhIaGhoQAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

    private var valid: [UInt8] {
        [UInt8](Data(base64Encoded: still) ?? Data())
    }

    func testPageOutputIsAccepted() {
        XCTAssertNil(BadgePacket.problem(with: valid))
    }

    func testPacketsKeepOrderAndSize() {
        let packets = BadgePacket.packets(from: valid)
        XCTAssertTrue(packets.allSatisfy { $0.count == 16 })
        XCTAssertEqual(packets.flatMap { [UInt8]($0) }, valid)
    }

    func testBadDataIsRefused() {
        XCTAssertNotNil(BadgePacket.problem(with: []))
        XCTAssertNotNil(BadgePacket.problem(with: Array(valid.dropLast())))
        XCTAssertNotNil(BadgePacket.problem(with: Array(valid.prefix(64))))
        XCTAssertNotNil(BadgePacket.problem(with: Array(valid.dropLast(16))))
        XCTAssertNotNil(BadgePacket.problem(with: valid + [UInt8](repeating: 0, count: 16)))
        var wrongStart = valid
        wrongStart[0] = 0
        XCTAssertNotNil(BadgePacket.problem(with: wrongStart))
    }

    func testSizeLimit() {
        // 738 blocks fill 8182 bytes, padded to 8192. One more block goes over.
        XCTAssertNil(BadgePacket.problem(with: stream(blocks: 738)))
        XCTAssertNotNil(BadgePacket.problem(with: stream(blocks: 739)))
    }

    func testLiveFrame() {
        var frame = Frame(repeating: 0, count: Badge.width)
        frame[0] = 0x0001  // top LED of the first column
        frame[1] = 0x0400  // bottom LED of the second column
        frame[43] = 0xFFFF // more bits than the badge has rows
        let bytes = [UInt8](LivePacket.frame(frame))
        XCTAssertEqual(bytes.count, 89)
        XCTAssertEqual(bytes.count, LivePacket.frameSize)
        XCTAssertEqual(Array(bytes[0..<5]), [0x03, 0x01, 0x00, 0x00, 0x04])
        XCTAssertEqual(Array(bytes[87..<89]), [0xFF, 0x07])
        // A frame that is too short or too long still fills exactly one packet.
        XCTAssertEqual(LivePacket.frame([]).count, 89)
        XCTAssertEqual(LivePacket.frame(Frame(repeating: 1, count: 60)).count, 89)
    }

    private func stream(blocks: Int) -> [UInt8] {
        var bytes = Array("wang".utf8) + [UInt8](repeating: 0, count: 60 + blocks * 11)
        bytes[16] = UInt8(blocks / 256)
        bytes[17] = UInt8(blocks % 256)
        while bytes.count % 16 != 0 { bytes.append(0) }
        return bytes
    }
}
