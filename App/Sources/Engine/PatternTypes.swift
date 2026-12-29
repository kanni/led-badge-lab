import Foundation

/// The badge: 44 columns of 11 LEDs. A frame holds one number for each column, bit 0 is the top LED.
typealias Frame = [UInt16]

enum Badge {
    static let width = 44
    static let height = 11
    /// The most frames the original firmware takes in one animation.
    static let maxFrames = 40
    /// The most frames any badge takes: on and off with the lean firmware.
    static let longFrames = LeanBadge.maxFrames(shaded: false)
    /// The firmware the user's badge runs. The model sets it when the app starts and when the setting changes,
    /// before anything is drawn for it; it is only read everywhere else.
    static var firmware = Firmware.original

    /// The most frames one animation may have on the user's badge.
    static func frameLimit(shaded: Bool = false) -> Int {
        firmware == .lean ? LeanBadge.maxFrames(shaded: shaded) : maxFrames
    }
    static let allRows: UInt16 = 2047
    /// Frames per second for each badge speed. Speed 1 was measured on a real badge, the rest are scaled.
    static let framesPerSecond: [Double] = [1.2, 1.3, 2, 2.4, 2.8, 4.5, 7.5, 15].map { $0 * 2.5 }
    static let bayer: [Double] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
}

/// One slider: its name, range, step and starting value, and the range used for random values.
struct Control {
    let key: String
    let name: String
    let low: Double
    let high: Double
    let step: Double
    let start: Double
    var randomLow = 0.0
    var randomHigh = 0.0

    var range: ClosedRange<Double> { low...high }
}

/// A function a layer can start from.
struct LayerFunction {
    let key: String
    let name: String
    let source: String
    let sliders: [Control]

    private static func slider(_ name: String, _ low: Double, _ high: Double, _ step: Double, _ start: Double,
                               _ randomLow: Double, _ randomHigh: Double) -> Control {
        Control(key: "", name: name, low: low, high: high, step: step, start: start,
                randomLow: randomLow, randomHigh: randomHigh)
    }

    private static func cycles(_ name: String = "Cycles per loop", _ start: Double = 1) -> Control {
        slider(name, -4, 4, 1, start, -2, 2)
    }

    static let all: [LayerFunction] = {
        var list: [LayerFunction] = []
        list.append(LayerFunction(key: "wave", name: "Sine wave",
                      source: "sin(tau*((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t) + d)",
                      sliders: [slider("Wave length", 2, 60, 0.5, 18, 8, 34), slider("Angle", -90, 90, 1, 20, -90, 90),
                                cycles(), slider("Phase", 0, 6.3, 0.1, 0, 0, 6.3)]))
        list.append(LayerFunction(key: "rings", name: "Rings",
                      source: "sin(tau*(hypot(x - c, y*d)/a - b*t))",
                      sliders: [slider("Ring spacing", 2, 40, 0.5, 12, 7, 22), cycles(),
                                slider("Centre x", -22, 22, 0.5, 0, -16, 16), slider("Flatten", 0.3, 3, 0.1, 1, 0.7, 2)]))
        list.append(LayerFunction(key: "rays", name: "Rays",
                      source: "sin(a*atan2(y, x - c) + d*hypot(x - c, y)/5 - tau*b*t)",
                      sliders: [slider("Rays", 1, 12, 1, 3, 1, 5), cycles(),
                                slider("Centre x", -22, 22, 0.5, 0, -10, 10), slider("Twist", -6, 6, 0.1, 2, -3, 3)]))
        list.append(LayerFunction(key: "noise", name: "Noise",
                      source: "3*noise(x/a + c, y/b, 4*d*t, 4*d) - 1.5",
                      sliders: [slider("Width", 1, 24, 0.5, 8, 4, 14), slider("Height", 1, 12, 0.5, 4, 2, 7),
                                slider("Seed", 0, 100, 1, 7, 0, 100), slider("Changes per loop", 1, 4, 1, 1, 1, 2)]))
        list.append(LayerFunction(key: "cells", name: "Cells",
                      source: "1 - 2*cells(x/a + b, y/a, c*t)*d",
                      sliders: [slider("Cell size", 2, 20, 0.5, 8, 5, 12), slider("Shift", 0, 50, 0.5, 3, 0, 50),
                                cycles("Drift cycles"), slider("Sharpness", 0.5, 3, 0.1, 1.2, 0.9, 1.8)]))
        list.append(LayerFunction(key: "scope", name: "Oscilloscope",
                      source: "1 - abs(y - a*sin(tau*(x/b - c*t))*cos(pi*x/88))/d",
                      sliders: [slider("Height", 0, 5, 0.1, 4, 2, 5), slider("Wave length", 4, 60, 0.5, 20, 10, 40),
                                cycles(), slider("Thickness", 0.3, 6, 0.1, 1, 0.6, 2.5)]))
        list.append(LayerFunction(key: "blob", name: "Moving dot",
                      source: "1 - hypot(x - a*sin(tau*t), y - b*cos(tau*d*t))/c",
                      sliders: [slider("Sway x", 0, 22, 0.5, 15, 6, 18), slider("Sway y", 0, 5, 0.25, 2, 0, 4),
                                slider("Radius", 1, 24, 0.5, 6, 3, 9), slider("Vertical cycles", 0, 5, 1, 2, 0, 3)]))
        list.append(LayerFunction(key: "shape", name: "Shape",
                      source: "1 - (abs(x/a)^d + abs(y/b)^d)^(1/d) * (1 + c*sin(tau*t))",
                      sliders: [slider("Width", 1, 30, 0.5, 12, 5, 20), slider("Height", 1, 10, 0.25, 4, 2, 5),
                                slider("Pulse", 0, 0.8, 0.05, 0.3, 0, 0.5), slider("Corners", 0.4, 8, 0.1, 2, 0.6, 6)]))
        list.append(LayerFunction(key: "checks", name: "Checks",
                      source: "sign(sin(pi*(x + .25)/a - tau*c*t) * sin(pi*(y + .25)/b - tau*d*t))",
                      sliders: [slider("Width", 1, 16, 0.5, 5, 3, 9), slider("Height", 1, 11, 0.5, 4, 2, 6),
                                cycles("Move x"), cycles("Move y", 0)]))
        list.append(LayerFunction(key: "ramp", name: "Sawtooth",
                      source: "saw((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t + d)",
                      sliders: [slider("Length", 2, 60, 0.5, 16, 8, 30), slider("Angle", -90, 90, 1, -35, -90, 90),
                                cycles(), slider("Phase", 0, 1, 0.05, 0, 0, 1)]))
        list.append(LayerFunction(key: "bits", name: "Bit logic",
                      source: "2*mod(bxor(floor(x + 22.01 + 2^a*c*t), floor(y + 5.01 + 2^a*d*t)) * b, 2^a)/(2^a) - 1",
                      sliders: [slider("Bits", 1, 5, 1, 3, 2, 4), slider("Multiplier", 1, 7, 1, 1, 1, 5),
                                cycles("Move x"), cycles("Move y", 0)]))
        list.append(LayerFunction(key: "random", name: "Random pixels",
                      source: "2*rnd(x/b + 50, y/b + 50, floor(mod(a*t + .001, a)) + c*99) - 1",
                      sliders: [slider("Changes per loop", 1, 40, 1, 10, 4, 20), slider("Block size", 1, 8, 1, 1, 1, 3),
                                slider("Seed", 0, 50, 1, 1, 0, 50), slider("Not used", 0, 1, 1, 0, 0, 0)]))
        list.append(LayerFunction(key: "custom", name: "My formula",
                      source: "sin(a*x/10 + tau*t) * cos(b*y/5 - tau*t) + c*r/10",
                      sliders: [slider("a", -10, 10, 0.1, 3, -6, 6), slider("b", -10, 10, 0.1, 2, -6, 6),
                                slider("c", -10, 10, 0.1, 0, -1, 1), slider("d", -10, 10, 0.1, 1, -4, 4)]))
        return list
    }()

    static let byKey: [String: LayerFunction] = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })

    static func named(_ key: String) -> LayerFunction {
        byKey[key] ?? all[0]
    }
}

struct Layer: Codable, Equatable {
    var f: String
    var src: String
    var v: [Double]
    var op: Int
    var amt: Double
    var on: Bool

    static let operations = ["Add", "Multiply", "Highest", "Lowest", "Difference", "Bend the next layers"]
    static let bend = 5

    init(_ f: String, _ v: [Double]? = nil, op: Int = 0, amt: Double = 1, src: String? = nil) {
        let function = LayerFunction.named(f)
        self.f = function.key
        self.v = v ?? function.sliders.map { $0.start }
        self.op = op
        self.amt = amt
        self.on = true
        self.src = src ?? function.source
    }

    var function: LayerFunction { LayerFunction.named(f) }
}

/// Everything about a pattern apart from its layers: output, space and time.
struct PatternSettings: Codable, Equatable {
    var level = 0.3
    var gain = 1.0
    var w = 0.3
    var k = 1.0
    var zoom = 1.0
    var rot = 0.0
    var spin = 0.0
    var px = 0.0
    var py = 0.0
    var N = 40
    var speed = 4
    var at = 0.0
    var mv = 1
    var mode = 0
    var sym = 0
    var still = 0
    var inv = false
    var row = 5
    var n = ""
    /// The curve that `wav` reads: 24 values from -1 to 1. Without one it is a sine. Left out of files when nil.
    var curve: [Double]?
    /// How much the size breathes once per loop, 0.05 to 0.8. Left out of files when nil.
    var pulse: Double?
    /// 16 levels of brightness in place of on and off, for a badge with the lean firmware. Left out of files when nil.
    var soft: Bool?

    static let output: [Control] = [
        Control(key: "level", name: "Level", low: -2, high: 2, step: 0.01, start: 0.3),
        Control(key: "gain", name: "Contrast", low: 0.2, high: 5, step: 0.05, start: 1),
        Control(key: "w", name: "Band width", low: 0.05, high: 0.9, step: 0.01, start: 0.3),
        Control(key: "k", name: "Bands", low: 0.25, high: 4, step: 0.25, start: 1)
    ]
    static let space: [Control] = [
        Control(key: "zoom", name: "Zoom", low: 0.3, high: 3, step: 0.05, start: 1),
        Control(key: "rot", name: "Rotate", low: -180, high: 180, step: 1, start: 0),
        Control(key: "spin", name: "Turns per loop", low: -2, high: 2, step: 1, start: 0),
        Control(key: "px", name: "Move x", low: -22, high: 22, step: 0.5, start: 0),
        Control(key: "py", name: "Move y", low: -6, high: 6, step: 0.5, start: 0)
    ]
    static let pulseDepth = Control(key: "pulse", name: "Breathing", low: 0.05, high: 0.8, step: 0.05, start: 0.25)
    /// Files may hold as many frames as the lean firmware takes. How many play follows from the badge: `Design.frameCount`.
    static let frames = Control(key: "N", name: "Frames", low: 4, high: Double(Badge.longFrames), step: 1, start: 40)
    static let badgeSpeed = Control(key: "speed", name: "Badge speed", low: 1, high: 8, step: 1, start: 4)
    static let moment = Control(key: "at", name: "Moment", low: 0, high: 0.99, step: 0.01, start: 0)
    static let repeats = Control(key: "mv", name: "Repeats per loop", low: -3, high: 3, step: 1, start: 1)

    static let modes = ["Above the level", "Outline at the level", "Repeating bands", "Dithered shades"]
    static let symmetries = ["None", "Left and right", "All four sides", "Kaleidoscope"]

    /// How much of the badge is lit is set by the level, or by the band width in the two outline modes.
    var usesBandWidth: Bool { mode == 1 || mode == 2 }
    var amountControl: Control { usesBandWidth ? Self.output[2] : Self.output[0] }
    var amountValue: Double {
        get { usesBandWidth ? w : level }
        set { if usesBandWidth { w = newValue } else { level = newValue } }
    }

    subscript(key: String) -> Double {
        get {
            switch key {
            case "level": return level
            case "gain": return gain
            case "w": return w
            case "k": return k
            case "zoom": return zoom
            case "rot": return rot
            case "spin": return spin
            case "px": return px
            case "py": return py
            case "N": return Double(N)
            case "speed": return Double(speed)
            case "at": return at
            case "mv": return Double(mv)
            default: return 0
            }
        }
        set {
            switch key {
            case "level": level = newValue
            case "gain": gain = newValue
            case "w": w = newValue
            case "k": k = newValue
            case "zoom": zoom = newValue
            case "rot": rot = newValue
            case "spin": spin = newValue
            case "px": px = newValue
            case "py": py = newValue
            case "N": N = Int(newValue)
            case "speed": speed = Int(newValue)
            case "at": at = newValue
            case "mv": mv = Int(newValue)
            default: break
            }
        }
    }
}
