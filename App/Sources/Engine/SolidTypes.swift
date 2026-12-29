import Foundation

/// Everything about a 3D design.
struct SolidSettings: Codable, Equatable {
    var shape = "cube"
    var size = 2.85
    var wide = 1.0
    var persp = 0.0
    var rx = 23.0
    var ry = 0.0
    var rz = 0.0
    var sy = 1
    var sx = 0
    var sz = 0
    var sway = 0.0
    var swing = 0.0
    var wob = 0.0
    var pulse = 0.0
    var num = 1
    var off = 45.0
    var fill = 0
    var back = 0
    var go = 0
    var short = true
    var bg = ""
    var bga = 14.0
    var N = 40
    var speed = 4
    var at = 0.0
    var still = 0
    var inv = false
    var mir = false
    var n = ""
    /// The pattern behind the shape in dim levels of brightness, for a badge with the lean firmware. Left out of files when nil.
    var soft: Bool?

    static let look: [Control] = [
        Control(key: "size", name: "Size", low: 1, high: 8, step: 0.05, start: 2.85),
        Control(key: "wide", name: "Stretch", low: 0.4, high: 3, step: 0.05, start: 1),
        Control(key: "persp", name: "Perspective", low: 0, high: 0.3, step: 0.02, start: 0)
    ]
    static let angles: [Control] = [
        Control(key: "rx", name: "Tilt", low: -90, high: 90, step: 1, start: 23),
        Control(key: "ry", name: "Turn", low: -180, high: 180, step: 1, start: 0),
        Control(key: "rz", name: "Roll", low: -180, high: 180, step: 1, start: 0)
    ]
    static let movement: [Control] = [
        Control(key: "sy", name: "Spins per loop", low: -3, high: 3, step: 1, start: 1),
        Control(key: "sx", name: "Tumbles per loop", low: -3, high: 3, step: 1, start: 0),
        Control(key: "sz", name: "Rolls per loop", low: -3, high: 3, step: 1, start: 0),
        Control(key: "sway", name: "Nodding", low: 0, high: 60, step: 1, start: 0),
        Control(key: "swing", name: "Swinging", low: 0, high: 90, step: 1, start: 0),
        Control(key: "wob", name: "Wobble", low: 0, high: 45, step: 1, start: 0),
        Control(key: "pulse", name: "Breathing", low: 0, high: 0.8, step: 0.05, start: 0)
    ]
    static let copies: [Control] = [
        Control(key: "num", name: "Copies", low: 1, high: 5, step: 1, start: 1),
        Control(key: "off", name: "Stagger", low: 0, high: 360, step: 5, start: 45)
    ]
    static let backgroundAmount = Control(key: "bga", name: "Background amount", low: 3, high: 50, step: 1, start: 14)

    static let surfaces = ["Outline", "Solid, shaded"]
    static let farEdges = ["Hidden", "Dotted", "Shown"]
    static let travels = ["Stay", "Side to side", "Cross the badge", "Up and down", "Towards you", "Orbit"]
    /// Keys whose values are angles.
    static let degrees: Set<String> = ["rx", "ry", "rz", "sway", "swing", "wob", "off"]

    var solid: Solid { Solid.named(shape) }

    subscript(key: String) -> Double {
        get {
            switch key {
            case "size": return size
            case "wide": return wide
            case "persp": return persp
            case "rx": return rx
            case "ry": return ry
            case "rz": return rz
            case "sy": return Double(sy)
            case "sx": return Double(sx)
            case "sz": return Double(sz)
            case "sway": return sway
            case "swing": return swing
            case "wob": return wob
            case "pulse": return pulse
            case "num": return Double(num)
            case "off": return off
            case "bga": return bga
            case "N": return Double(N)
            case "speed": return Double(speed)
            case "at": return at
            default: return 0
            }
        }
        set {
            switch key {
            case "size": size = newValue
            case "wide": wide = newValue
            case "persp": persp = newValue
            case "rx": rx = newValue
            case "ry": ry = newValue
            case "rz": rz = newValue
            case "sy": sy = Int(newValue)
            case "sx": sx = Int(newValue)
            case "sz": sz = Int(newValue)
            case "sway": sway = newValue
            case "swing": swing = newValue
            case "wob": wob = newValue
            case "pulse": pulse = newValue
            case "num": num = Int(newValue)
            case "off": off = newValue
            case "bga": bga = newValue
            case "N": N = Int(newValue)
            case "speed": speed = Int(newValue)
            case "at": at = newValue
            default: break
            }
        }
    }
}

/// The part of a 3D design that a motion preset sets.
struct MotionValues: Equatable {
    var sy = 0
    var sx = 0
    var sz = 0
    var sway = 0.0
    var swing = 0.0
    var wob = 0.0
    var pulse = 0.0
    var go = 0

    init() {}

    init(of o: SolidSettings) {
        sy = o.sy
        sx = o.sx
        sz = o.sz
        sway = o.sway
        swing = o.swing
        wob = o.wob
        pulse = o.pulse
        go = o.go
    }

    func apply(to o: inout SolidSettings) {
        o.sy = sy
        o.sx = sx
        o.sz = sz
        o.sway = sway
        o.swing = swing
        o.wob = wob
        o.pulse = pulse
        o.go = go
    }
}

struct Motion {
    let key: String
    let name: String
    let change: (inout MotionValues) -> Void

    static let all: [Motion] = {
        var list: [Motion] = []
        list.append(Motion(key: "spin", name: "Spin") { $0.sy = 1 })
        list.append(Motion(key: "swing", name: "Swing") { $0.swing = 55; $0.sway = 12 })
        list.append(Motion(key: "tumble", name: "Tumble") { $0.sy = 1; $0.sx = 1 })
        list.append(Motion(key: "wobble", name: "Wobble") { $0.sy = 1; $0.wob = 22 })
        list.append(Motion(key: "breathe", name: "Breathe") { $0.sy = 1; $0.pulse = 0.45 })
        list.append(Motion(key: "bounce", name: "Side to side") { $0.sy = 1; $0.go = 1 })
        list.append(Motion(key: "roll", name: "Roll across") { $0.sz = 1; $0.go = 2 })
        list.append(Motion(key: "hover", name: "Float up and down") { $0.sy = 1; $0.go = 3 })
        list.append(Motion(key: "fly", name: "Fly towards you") { $0.sz = 1; $0.go = 4 })
        list.append(Motion(key: "orbit", name: "Orbiting pair") { $0.sy = 1; $0.go = 5 })
        list.append(Motion(key: "still", name: "No motion") { _ in })
        return list
    }()

    static func named(_ key: String) -> Motion {
        all.first { $0.key == key } ?? all[0]
    }

    /// The values of a motion for a shape. Shapes that spin around another axis get the spin there.
    static func values(_ key: String, shape: String) -> MotionValues {
        var m = MotionValues()
        named(key).change(&m)
        let solid = Solid.named(shape)
        if let axis = solid.spinAxis, m.sy != 0 {
            switch axis {
            case .x: m.sx = m.sx != 0 ? m.sx : m.sy
            case .z: m.sz = m.sz != 0 ? m.sz : m.sy
            }
            m.sy = 0
        }
        if solid.isFlat && (m.pulse != 0 || m.go == 3) {
            m.sy = 0
        }
        return m
    }

    /// The key of the motion a design uses, or an empty text if it matches none.
    static func key(of o: SolidSettings) -> String {
        let current = MotionValues(of: o)
        return all.first { values($0.key, shape: o.shape) == current }?.key ?? ""
    }
}

extension SolidSettings {
    /// Default settings for a shape, with its own starting tilt.
    static func base(_ shape: String) -> SolidSettings {
        var o = SolidSettings()
        let solid = Solid.named(shape)
        o.shape = solid.key
        if let tilt = solid.tilt { o.rx = tilt }
        if let roll = solid.roll { o.rz = roll }
        return o
    }

    /// A shape with a motion. Sizes are set by the caller.
    static func design(_ shape: String, _ motion: String) -> SolidSettings {
        var o = base(shape)
        Motion.values(motion, shape: shape).apply(to: &o)
        o.num = motion == "fly" ? 4 : motion == "orbit" ? 2 : 1
        let solid = Solid.named(shape)
        if motion == "fly" {
            o.off = 0
        } else if motion == "still" && !solid.isFlat && !solid.isLong {
            o.ry = 30
        }
        return o
    }
}
