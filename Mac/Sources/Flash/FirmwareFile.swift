import CryptoKit
import Foundation

/// The two boards the badge was made with. They need different firmware files.
enum BadgeBoard: String, Equatable, Sendable {
    case usbC, microUSB

    var name: String {
        switch self {
        case .usbC: return "USB-C"
        case .microUSB: return "Micro USB"
        }
    }

    /// Guessed from the file name, as the releases name their files. "micro-usb" is looked for first.
    static func guess(fromFileName name: String) -> BadgeBoard? {
        let lower = name.lowercased()
        if ["micro-usb", "micro_usb", "microusb"].contains(where: { lower.contains($0) }) { return .microUSB }
        if ["usb-c", "usb_c", "usbc"].contains(where: { lower.contains($0) }) { return .usbC }
        return nil
    }
}

/// A firmware file that has passed the checks and may be flashed.
struct FirmwareFile: Equatable, Sendable {
    let url: URL
    /// The last path component.
    let name: String
    /// In bytes.
    let size: Int
    /// Lowercase hex, 64 characters. The releases publish it next to the file.
    let sha256: String
    let board: BadgeBoard?

    /// The program memory of the CH582: 448 KiB.
    static let maximumSize = 448 * 1024

    static func load(_ url: URL) throws -> FirmwareFile {
        let name = url.lastPathComponent
        // The extension is checked first: an .elf that was dropped by mistake is not read at all.
        try checkExtension(of: name)

        // An alias or a link counts as the file it points to.
        let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true else { throw FirmwareFileError.unreadable }
        // A huge file is refused by its size, without reading it into memory.
        if let size = values?.fileSize, size > maximumSize { throw FirmwareFileError.tooLarge(size) }

        guard let data = try? Data(contentsOf: url) else { throw FirmwareFileError.unreadable }
        try check(name: name, data: data)
        return FirmwareFile(url: url,
                            name: name,
                            size: data.count,
                            sha256: sha256(of: data),
                            board: BadgeBoard.guess(fromFileName: name))
    }

    /// All checks that need only the name and the bytes.
    static func check(name: String, data: Data) throws {
        try checkExtension(of: name)
        if data.isEmpty { throw FirmwareFileError.empty }
        if data.count > maximumSize { throw FirmwareFileError.tooLarge(data.count) }
        // The flashing tool goes by the content: it would convert an ELF file and decode a file of
        // hex digits, whatever their names say. Only raw binaries are let through.
        if data.starts(with: [0x7F, 0x45, 0x4C, 0x46]) { throw FirmwareFileError.notBinary("elf") }
        if data.allSatisfy({ isHexText($0) }) { throw FirmwareFileError.notBinary("hex") }
    }

    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func checkExtension(of name: String) throws {
        let ext = (name as NSString).pathExtension.lowercased()
        if ext != "bin" { throw FirmwareFileError.notBinary(ext) }
    }

    /// Hex digits, a colon, or a line end: what an Intel HEX file or a plain hex dump is made of.
    private static func isHexText(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x30...0x39, 0x41...0x46, 0x61...0x66, 0x3A, 0x0A, 0x0D: return true
        default: return false
        }
    }
}

enum FirmwareFileError: LocalizedError, Equatable {
    case unreadable
    case empty
    /// The size of the file in bytes.
    case tooLarge(Int)
    /// The extension of the file, lowercase and without the dot. Empty if it has none.
    case notBinary(String)

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "This file could not be read."
        case .empty:
            return "This file is empty."
        case .tooLarge:
            return "This file is larger than the badge’s 448 KiB of program memory."
        case .notBinary(let ext):
            if ext.isEmpty || ext == "bin" {
                return "This is not a firmware file. Take the file that ends in .bin."
            }
            return "This is a .\(ext) file. Take the file that ends in .bin."
        }
    }
}
