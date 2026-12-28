import Foundation

/// Reads JSON into the same kind of values as JSONSerialization: dictionaries, arrays, texts,
/// NSNumber for numbers and for true and false, and NSNull.
///
/// The app does not use JSONSerialization for reading, because that can be off by the last digit
/// of a number. A level of 0.35 has to come back as exactly 0.35, or a design would no longer
/// equal the preset it came from.
enum MiniJSON {
    static func parse(_ data: Data) -> Any? {
        var reader = Reader(bytes: [UInt8](data))
        return reader.document()
    }

    static func parse(_ text: String) -> Any? {
        var reader = Reader(bytes: Array(text.utf8))
        return reader.document()
    }

    private struct Reader {
        let bytes: [UInt8]
        var i = 0

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        mutating func document() -> Any? {
            // A file may start with a byte order mark.
            if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF { i = 3 }
            guard let value = value(depth: 0) else { return nil }
            skipSpace()
            return i == bytes.count ? value : nil
        }

        private mutating func skipSpace() {
            while i < bytes.count, bytes[i] == 32 || bytes[i] == 9 || bytes[i] == 10 || bytes[i] == 13 { i += 1 }
        }

        private mutating func take(_ word: String) -> Bool {
            let w = Array(word.utf8)
            guard i + w.count <= bytes.count, Array(bytes[i..<i + w.count]) == w else { return false }
            i += w.count
            return true
        }

        private mutating func value(depth: Int) -> Any? {
            guard depth < 64 else { return nil }
            skipSpace()
            guard i < bytes.count else { return nil }
            switch bytes[i] {
            case UInt8(ascii: "{"): return object(depth: depth)
            case UInt8(ascii: "["): return array(depth: depth)
            case UInt8(ascii: "\""): return string()
            case UInt8(ascii: "t"): return take("true") ? NSNumber(value: true) : nil
            case UInt8(ascii: "f"): return take("false") ? NSNumber(value: false) : nil
            case UInt8(ascii: "n"): return take("null") ? NSNull() : nil
            default: return number()
            }
        }

        private mutating func object(depth: Int) -> Any? {
            i += 1
            var result: [String: Any] = [:]
            skipSpace()
            if i < bytes.count, bytes[i] == UInt8(ascii: "}") {
                i += 1
                return result
            }
            while true {
                skipSpace()
                guard i < bytes.count, bytes[i] == UInt8(ascii: "\""), let key = string() else { return nil }
                skipSpace()
                guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { return nil }
                i += 1
                guard let item = value(depth: depth + 1) else { return nil }
                result[key] = item
                skipSpace()
                guard i < bytes.count else { return nil }
                if bytes[i] == UInt8(ascii: ",") {
                    i += 1
                } else if bytes[i] == UInt8(ascii: "}") {
                    i += 1
                    return result
                } else {
                    return nil
                }
            }
        }

        private mutating func array(depth: Int) -> Any? {
            i += 1
            var result: [Any] = []
            skipSpace()
            if i < bytes.count, bytes[i] == UInt8(ascii: "]") {
                i += 1
                return result
            }
            while true {
                guard let item = value(depth: depth + 1) else { return nil }
                result.append(item)
                skipSpace()
                guard i < bytes.count else { return nil }
                if bytes[i] == UInt8(ascii: ",") {
                    i += 1
                } else if bytes[i] == UInt8(ascii: "]") {
                    i += 1
                    return result
                } else {
                    return nil
                }
            }
        }

        private mutating func hex4() -> UInt32? {
            guard i + 4 <= bytes.count else { return nil }
            var value: UInt32 = 0
            for _ in 0..<4 {
                let c = UInt32(bytes[i])
                let digit: UInt32
                if c >= 48 && c <= 57 {
                    digit = c - 48
                } else if c >= 65 && c <= 70 {
                    digit = c - 55
                } else if c >= 97 && c <= 102 {
                    digit = c - 87
                } else {
                    return nil
                }
                value = value * 16 + digit
                i += 1
            }
            return value
        }

        private mutating func string() -> String? {
            i += 1
            var out: [UInt8] = []
            while i < bytes.count {
                let c = bytes[i]
                if c == UInt8(ascii: "\"") {
                    i += 1
                    return String(decoding: out, as: UTF8.self)
                }
                if c < 32 { return nil }
                if c != UInt8(ascii: "\\") {
                    out.append(c)
                    i += 1
                    continue
                }
                i += 1
                guard i < bytes.count else { return nil }
                let e = bytes[i]
                i += 1
                switch e {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): out.append(e)
                case UInt8(ascii: "b"): out.append(8)
                case UInt8(ascii: "f"): out.append(12)
                case UInt8(ascii: "n"): out.append(10)
                case UInt8(ascii: "r"): out.append(13)
                case UInt8(ascii: "t"): out.append(9)
                case UInt8(ascii: "u"):
                    guard var code = hex4() else { return nil }
                    if code >= 0xD800 && code < 0xDC00 {
                        // The first half of a pair. Without its second half it becomes a replacement mark.
                        let start = i
                        var paired = false
                        if i + 1 < bytes.count, bytes[i] == UInt8(ascii: "\\"), bytes[i + 1] == UInt8(ascii: "u") {
                            i += 2
                            if let low = hex4(), low >= 0xDC00 && low < 0xE000 {
                                code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                                paired = true
                            }
                        }
                        if !paired {
                            i = start
                            code = 0xFFFD
                        }
                    } else if code >= 0xDC00 && code < 0xE000 {
                        code = 0xFFFD
                    }
                    let scalar = Unicode.Scalar(code) ?? Unicode.Scalar(UInt8(63))
                    out.append(contentsOf: Array(String(Character(scalar)).utf8))
                default:
                    return nil
                }
            }
            return nil
        }

        private mutating func number() -> Any? {
            let start = i
            while i < bytes.count {
                let c = bytes[i]
                let isDigit = c >= 48 && c <= 57
                let isSign = c == UInt8(ascii: "-") || c == UInt8(ascii: "+")
                let isOther = c == UInt8(ascii: ".") || c == UInt8(ascii: "e") || c == UInt8(ascii: "E")
                if !(isDigit || isSign || isOther) { break }
                i += 1
            }
            guard i > start, i - start < 400 else { return nil }
            let first = bytes[start]
            guard first == UInt8(ascii: "-") || (first >= 48 && first <= 57) else { return nil }
            let text = String(decoding: bytes[start..<i], as: UTF8.self)
            // Double(String) is exact: it gives the nearest number that a Double can hold.
            guard let value = Double(text) else { return nil }
            return NSNumber(value: value)
        }
    }
}
