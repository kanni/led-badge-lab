import Foundation

/// Doom's picture, and the game files it is read from. The game itself is in `App/Doom`.
enum DoomPicture {
    /// The size the game draws in.
    static let width = 320
    static let height = 200
    /// The lowest rows hold the status bar with the health and the ammunition.
    static let statusBarHeight = 32

    /// The picture as greys, for `LiveImage`. A pixel is 0x00RRGGBB.
    static func grey(_ pixels: [UInt32], width: Int = DoomPicture.width, height: Int = DoomPicture.height) -> GreyImage {
        guard width > 0, height > 0, pixels.count >= width * height else { return GreyImage() }
        var out = [UInt8](repeating: 0, count: width * height)
        for i in 0..<(width * height) {
            let pixel: UInt32 = pixels[i]
            let red: UInt32 = (pixel >> 16) & 255, green: UInt32 = (pixel >> 8) & 255, blue: UInt32 = pixel & 255
            out[i] = UInt8((red * 54 + green * 183 + blue * 19) >> 8)
        }
        return GreyImage(width: width, height: height, pixels: out)
    }

    /// How the picture becomes a frame at first: the widest strip, around the middle of the view above the status bar.
    static var startLook: LiveLook {
        var look = LiveLook()
        let strip: Double = Double(width) * Double(Badge.height) / Double(Badge.width)
        let free: Double = (Double(height) - strip) / 2
        let top: Double = (Double(height - statusBarHeight) - strip) / 2
        look.panY = top / free - 1
        return look
    }
}

/// A game file: a WAD, as Doom calls it.
enum DoomFile {
    /// True for a name that ends in .wad, in capitals or not.
    static func hasGameName(_ name: String) -> Bool {
        name.lowercased().hasSuffix(".wad") && name.count > 4
    }

    /// Nil if the file can be played, or what is wrong with it in words for the user.
    /// `head` is the first 12 bytes, `size` the length of the file, and `lumps` reads the list of its parts:
    /// it is called with an offset and a length and returns those bytes, or nil.
    static func problem(head: [UInt8], size: Int, lumps: (Int, Int) -> [UInt8]?) -> String? {
        let notAGame = "This is not a Doom game file. Choose a file such as DOOM1.WAD, DOOM.WAD, DOOM2.WAD or freedoom1.wad."
        guard head.count >= 12 else { return notAGame }
        let kind = String(decoding: head[0..<4], as: UTF8.self)
        guard kind == "IWAD" || kind == "PWAD" else { return notAGame }
        func number(_ at: Int) -> Int {
            Int(head[at]) | Int(head[at + 1]) << 8 | Int(head[at + 2]) << 16 | Int(head[at + 3]) << 24
        }
        let count: Int = number(4), start: Int = number(8)
        guard count > 0, count <= 65536, start >= 12, start + count * 16 <= size,
              let list = lumps(start, count * 16), list.count == count * 16 else {
            return "This game file is damaged or not complete. Copy it again."
        }
        var names = Set<String>()
        for i in 0..<count {
            let at: Int = i * 16
            let offset: Int = Int(list[at]) | Int(list[at + 1]) << 8 | Int(list[at + 2]) << 16 | Int(list[at + 3]) << 24
            let length: Int = Int(list[at + 4]) | Int(list[at + 5]) << 8 | Int(list[at + 6]) << 16 | Int(list[at + 7]) << 24
            guard offset >= 0, length >= 0, offset + length <= size else {
                return "This game file is damaged or not complete. Copy it again."
            }
            let name: [UInt8] = Array(list[(at + 8)..<(at + 16)].prefix { $0 != 0 })
            names.insert(String(decoding: name, as: UTF8.self).uppercased())
        }
        // A whole game brings its colours and a first level. An add-on has only levels, and needs the game.
        guard names.contains("PLAYPAL"), names.contains("E1M1") || names.contains("MAP01") else {
            return kind == "PWAD"
                ? "This file is an add-on, not a whole game. Choose the game itself, such as DOOM1.WAD, DOOM.WAD, DOOM2.WAD or freedoom1.wad."
                : "This game file is not one of Doom or Doom II, so it can not be played here."
        }
        return nil
    }

    /// Reads what `problem(head:size:lumps:)` needs from a file.
    static func problem(at url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return "The file could not be opened."
        }
        defer { try? handle.close() }
        let size: Int = Int((try? handle.seekToEnd()) ?? 0)
        func read(_ offset: Int, _ length: Int) -> [UInt8]? {
            guard (try? handle.seek(toOffset: UInt64(offset))) != nil, let data = try? handle.read(upToCount: length) else { return nil }
            return [UInt8](data)
        }
        return problem(head: read(0, 12) ?? [], size: size, lumps: read)
    }
}
