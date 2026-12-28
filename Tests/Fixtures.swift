import Foundation
import XCTest

/// Golden data exported from the web version's own JavaScript.
enum Fixtures {
    static func load(_ name: String) -> Any {
        guard let url = Bundle(for: GoldenFrameTests.self).url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            XCTFail("Missing fixture \(name).json")
            return [String: Any]()
        }
        return object
    }

    static func list(_ name: String) -> [[String: Any]] {
        load(name) as? [[String: Any]] ?? []
    }

    static func map(_ name: String) -> [String: Any] {
        load(name) as? [String: Any] ?? [:]
    }

    /// A frame is written as three hex digits for each of the 44 columns.
    static func hex(_ frame: Frame) -> String {
        frame.map { column in
            let text = String(column, radix: 16)
            return String(repeating: "0", count: 3 - text.count) + text
        }.joined()
    }

    static func frame(_ hex: String) -> Frame {
        let characters = Array(hex)
        return stride(from: 0, to: characters.count, by: 3).map { i in
            UInt16(String(characters[i..<min(i + 3, characters.count)]), radix: 16) ?? 0
        }
    }

    static func json(_ design: Design) -> Any {
        guard let data = try? JSONEncoder().encode(design),
              let object = try? JSONSerialization.jsonObject(with: data) else { return [String: Any]() }
        return object
    }

    static func json(_ o: SolidSettings) -> Any {
        guard let data = try? JSONEncoder().encode(o),
              let object = try? JSONSerialization.jsonObject(with: data) else { return [String: Any]() }
        return object
    }

    /// Nil if two JSON values are the same, otherwise where they first differ.
    static func difference(_ a: Any?, _ b: Any?, at path: String = "") -> String? {
        if let x = a as? [String: Any], let y = b as? [String: Any] {
            for key in Set(x.keys).union(y.keys).sorted() {
                if let found = difference(x[key], y[key], at: path + "." + key) { return found }
            }
            return nil
        }
        if let x = a as? [Any], let y = b as? [Any] {
            if x.count != y.count { return "\(path): \(x.count) items, expected \(y.count)" }
            for i in 0..<x.count {
                if let found = difference(x[i], y[i], at: path + "[\(i)]") { return found }
            }
            return nil
        }
        if let x = a as? String, let y = b as? String {
            return x == y ? nil : "\(path): \"\(x)\", expected \"\(y)\""
        }
        if let x = a as? NSNumber, let y = b as? NSNumber {
            return abs(x.doubleValue - y.doubleValue) <= 1e-9 ? nil : "\(path): \(x), expected \(y)"
        }
        if a == nil && b == nil { return nil }
        if a is NSNull && b is NSNull { return nil }
        return "\(path): \(String(describing: a)), expected \(String(describing: b))"
    }
}
