import Foundation

/// A point in space: x to the right, y down, z away from the viewer.
struct Point3: Equatable {
    var x: Double
    var y: Double
    var z: Double

    init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }
}

/// A face of a solid with its outward direction and its middle.
struct SolidFace {
    let corners: [Int]
    let normal: Point3
    let middle: Point3
}

/// Corners and faces of a solid, or the lines of a wire shape, at one moment.
struct SolidGeometry {
    var corners: [Point3] = []
    var faces: [[Int]]?
    var lines: [[Point3]] = []
}

enum SpinAxis {
    case x, z
}

/// A 3D shape made of lines.
struct Solid {
    let key: String
    let name: String
    var geometry = SolidGeometry()
    /// The faces of `geometry`, turned outward. Nil for wire shapes and for shapes that change over time.
    var faces: [SolidFace]?
    /// Set for shapes that change during the loop.
    var animated: ((Double) -> SolidGeometry)?
    /// After 1/symmetry of a turn the shape looks the same again.
    var symmetry: Double?
    var tilt: Double?
    var roll: Double?
    var isBall = false
    var isFlat = false
    var weaves = false
    var isLong = false
    var spinAxis: SpinAxis?
    var hull: [Point3]?

    var canFill: Bool {
        faces != nil || (animated?(0).faces != nil) || isBall || isFlat
    }

    // MARK: Building blocks

    private static let tau = JS.tau

    static func loop(_ n: Int, _ point: (Double) -> Point3) -> [Point3] {
        (0...n).map { point(Double($0) / Double(n)) }
    }

    static func circle(_ n: Int, _ r: Double = 1) -> [Point3] {
        loop(n) { u in Point3(r * cos(u * tau), 0, r * sin(u * tau)) }
    }

    static func ring(_ k: Int) -> [(Double, Double)] {
        (0..<k).map { i in (cos(Double(i) * tau / Double(k)), sin(Double(i) * tau / Double(k))) }
    }

    static let boxCorners: [Point3] = (0..<8).map { i in
        Point3(i & 1 != 0 ? 1 : -1, i & 2 != 0 ? 1 : -1, i & 4 != 0 ? 1 : -1)
    }
    static let boxFaces: [[Int]] = [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]

    /// A pyramid, or two of them base to base when `low` is given.
    static func cone(_ k: Int, _ r: Double, _ top: Double, _ low: Double? = nil) -> SolidGeometry {
        var corners = ring(k).map { Point3($0.0 * r, low != nil ? 0 : 1, $0.1 * r) }
        corners.append(Point3(0, top, 0))
        if let low = low { corners.append(Point3(0, low, 0)) }
        var faces: [[Int]] = []
        if low == nil { faces.append(Array(0..<k)) }
        for i in 0..<k { faces.append([i, (i + 1) % k, k]) }
        if low != nil {
            for i in 0..<k { faces.append([i, (i + 1) % k, k + 1]) }
        }
        return SolidGeometry(corners: corners, faces: faces)
    }

    /// Two rings joined by sides. `scale` shrinks the first ring and `twist` turns it.
    static func prism(_ k: Int, _ r: Double, _ h: Double, _ scale: Double = 1, _ twist: Double = 0) -> SolidGeometry {
        var corners: [Point3] = []
        for (j, y) in [-h, h].enumerated() {
            for (a, b) in ring(k) {
                let q = j != 0 ? r : r * scale
                let w = j != 0 ? 0 : twist
                let c = cos(w), d = sin(w)
                corners.append(Point3((a * c - b * d) * q, y, (a * d + b * c) * q))
            }
        }
        var faces: [[Int]] = [Array(0..<k), (0..<k).map { $0 + k }]
        for i in 0..<k { faces.append([i, (i + 1) % k, (i + 1) % k + k, i + k]) }
        return SolidGeometry(corners: corners, faces: faces)
    }

    /// Points every face outward.
    static func outward(_ g: SolidGeometry, hull: [Point3]? = nil) -> [SolidFace] {
        (g.faces ?? []).map { face in
            let a = g.corners[face[0]], b = g.corners[face[1]], c = g.corners[face[2]]
            let u = Point3(b.x - a.x, b.y - a.y, b.z - a.z)
            let w = Point3(c.x - a.x, c.y - a.y, c.z - a.z)
            let n = Point3(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
            var sum = Point3(0, 0, 0)
            for i in face {
                sum.x += g.corners[i].x
                sum.y += g.corners[i].y
                sum.z += g.corners[i].z
            }
            let count = Double(face.count)
            let m = Point3(sum.x / count, sum.y / count, sum.z / count)
            let h = hull.map { $0[m.y > 0 ? 1 : 0] } ?? Point3(0, 0, 0)
            let side: Double = n.x * (m.x - h.x) + n.y * (m.y - h.y) + n.z * (m.z - h.z) < 0 ? -1 : 1
            let length = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
            let q = (length != 0 ? length : 1) * side
            return SolidFace(corners: face, normal: Point3(n.x / q, n.y / q, n.z / q), middle: m)
        }
    }

    private static func solid(_ key: String, _ name: String, _ geometry: SolidGeometry, symmetry: Double? = nil,
                              tilt: Double? = nil, hull: [Point3]? = nil) -> Solid {
        var s = Solid(key: key, name: name)
        s.geometry = geometry
        s.faces = outward(geometry, hull: hull)
        s.symmetry = symmetry
        s.tilt = tilt
        s.hull = hull
        return s
    }

    private static func wire(_ key: String, _ name: String, _ lines: [[Point3]], symmetry: Double? = nil,
                             tilt: Double? = nil, roll: Double? = nil, spin: SpinAxis? = nil,
                             ball: Bool = false, flat: Bool = false, weaves: Bool = false, long: Bool = false) -> Solid {
        var s = Solid(key: key, name: name)
        s.geometry = SolidGeometry(corners: [], faces: nil, lines: lines)
        s.symmetry = symmetry
        s.tilt = tilt
        s.roll = roll
        s.spinAxis = spin
        s.isBall = ball
        s.isFlat = flat
        s.weaves = weaves
        s.isLong = long
        return s
    }

    private static func changing(_ key: String, _ name: String, symmetry: Double? = nil, tilt: Double? = nil,
                                 spin: SpinAxis? = nil, long: Bool = false,
                                 _ at: @escaping (Double) -> SolidGeometry) -> Solid {
        var s = Solid(key: key, name: name)
        s.animated = at
        s.symmetry = symmetry
        s.tilt = tilt
        s.spinAxis = spin
        s.isLong = long
        return s
    }

    // MARK: The shapes

    private static func gem() -> SolidGeometry {
        var corners = ring(6).map { Point3($0.0 * 0.75, -0.95, $0.1 * 0.75) }
        corners += ring(6).map { Point3($0.0 * 1.35, -0.4, $0.1 * 1.35) }
        corners.append(Point3(0, 1.3, 0))
        var faces: [[Int]] = [[0, 1, 2, 3, 4, 5]]
        for i in 0..<6 { faces.append([i, (i + 1) % 6, (i + 1) % 6 + 6, i + 6]) }
        for i in 0..<6 { faces.append([i + 6, (i + 1) % 6 + 6, 12]) }
        return SolidGeometry(corners: corners, faces: faces)
    }

    private static func hourglass() -> SolidGeometry {
        let corners = [
            Point3(-1, -1.2, -1), Point3(1, -1.2, -1), Point3(1, -1.2, 1), Point3(-1, -1.2, 1), Point3(0, 0, 0),
            Point3(-1, 1.2, -1), Point3(1, 1.2, -1), Point3(1, 1.2, 1), Point3(-1, 1.2, 1)
        ]
        let faces = [[0, 1, 2, 3], [0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4],
                     [5, 6, 7, 8], [5, 6, 4], [6, 7, 4], [7, 8, 4], [8, 5, 4]]
        return SolidGeometry(corners: corners, faces: faces)
    }

    private static let flatRing: [Point3] = loop(48) { u in Point3(cos(u * tau), sin(u * tau), 0) }

    private static func globeLines() -> [[Point3]] {
        var lines = [circle(48)]
        for k in 0..<2 {
            lines.append(loop(48) { u in
                let a: Double = Double(k) * tau / 4
                let c: Double = cos(u * tau)
                return Point3(c * cos(a), sin(u * tau), c * sin(a))
            })
        }
        return lines
    }

    private static func heartLine() -> [Point3] {
        loop(28) { u in
            let a = u * tau
            let c1: Double = 13 * cos(a)
            let c2: Double = 5 * cos(2 * a)
            let c3: Double = 2 * cos(3 * a)
            let c4: Double = cos(4 * a)
            let y: Double = -(c1 - c2 - c3 - c4) / 13.5 + 0.05
            let x: Double = 1.15 * pow(sin(a), 3)
            return Point3(x, y, 0)
        }
    }

    private static func starLine() -> [Point3] {
        loop(10) { u in
            let i: Double = JS.round(u * 10)
            let r: Double = Int(i) % 2 != 0 ? 0.5 : 1.25
            return Point3(r * sin(i * tau / 10), -r * cos(i * tau / 10), 0)
        }
    }

    private static func helixLines() -> [[Point3]] {
        let offsets: [Double] = [0, 0.5]
        var lines: [[Point3]] = offsets.map { (o: Double) -> [Point3] in
            loop(90) { u in
                let angle: Double = (u * 1.5 + o) * tau
                return Point3((u - 0.5) * 11, sin(angle), cos(angle))
            }
        }
        for i in 0..<6 {
            let u: Double = (Double(i) + 0.5) / 6
            let a: Double = u * 1.5 * tau
            lines.append([Point3((u - 0.5) * 11, sin(a), cos(a)), Point3((u - 0.5) * 11, -sin(a), -cos(a))])
        }
        return lines
    }

    private static func ribbon(_ t: Double) -> SolidGeometry {
        let sides: [Double] = [-0.8, 0.8]
        var lines: [[Point3]] = sides.map { (s: Double) -> [Point3] in
            loop(80) { u in
                let b: Double = sin(tau * (u + t)) * 1.6
                let middle: Double = 0.5 * sin(tau * (u - t))
                return Point3((u - 0.5) * 11, middle + s * cos(b), s * sin(b))
            }
        }
        for i in 0..<10 {
            let u: Double = Double(i) / 9
            let b: Double = sin(tau * (u + t)) * 1.6
            let m: Double = 0.5 * sin(tau * (u - t))
            lines.append(sides.map { (s: Double) -> Point3 in Point3((u - 0.5) * 11, m + s * cos(b), s * sin(b)) })
        }
        return SolidGeometry(corners: [], faces: nil, lines: lines)
    }

    private static func spiralLines() -> [[Point3]] {
        let offsets: [Double] = [0, 0.5]
        return offsets.map { (o: Double) -> [Point3] in
            loop(60) { u in
                let a: Double = (u * 0.85 + o) * tau
                let r: Double = 0.08 + 0.92 * u
                return Point3(r * cos(a), r * sin(a), 0)
            }
        }
    }

    static let all: [Solid] = {
        var list: [Solid] = []
        list.append(solid("cube", "Cube", SolidGeometry(corners: boxCorners, faces: boxFaces), symmetry: 4))
        list.append(solid("pyramid", "Pyramid", cone(4, 1.5, -1.25), symmetry: 4, tilt: 14))
        list.append(solid("tetra", "Tetrahedron", cone(3, 1.45, -1.1), symmetry: 3, tilt: 12))
        list.append(solid("diamond", "Diamond", cone(4, 1.3, -1.45, 1.45), symmetry: 4, tilt: 12))
        list.append(solid("gem", "Gem", gem(), symmetry: 6, tilt: 12))
        list.append(solid("prism", "Hexagon", prism(6, 1.2, 0.8), symmetry: 6, tilt: 28))
        list.append(changing("morph", "Cube to pyramid", symmetry: 4, tilt: 18) { t in
            prism(4, 1.41, 1, JS.max(0.001, 0.5 + 0.5 * cos(tau * t)))
        })
        list.append(changing("twist", "Twisting box", symmetry: 4, tilt: 18) { t in
            prism(4, 1.41, 1, 1, 0.75 * sin(tau * t))
        })
        list.append(solid("hourglass", "Hourglass", hourglass(), symmetry: 4, tilt: 18,
              hull: [Point3(0, -0.8, 0), Point3(0, 0.8, 0)]))
        list.append(wire("globe", "Globe", globeLines(), symmetry: 4, tilt: 20, ball: true))
        list.append(wire("saturn", "Ringed planet", [circle(60, 1.9)], tilt: 20, roll: 14, spin: .z, ball: true))
        list.append(wire("ring", "Ring", [flatRing], symmetry: 2, tilt: 0, roll: 20))
        list.append(wire("coin", "Coin",
             [flatRing, [Point3(0, -0.45, 0), Point3(0.45, 0, 0), Point3(0, 0.45, 0), Point3(-0.45, 0, 0), Point3(0, -0.45, 0)]],
             symmetry: 2, tilt: 0, flat: true))
        list.append(wire("heart", "Heart", [heartLine()], symmetry: 2, tilt: 0, flat: true))
        list.append(wire("star", "Star", [starLine()], symmetry: 2, tilt: 0, flat: true))
        list.append(wire("infinity", "Infinity",
             [loop(100) { u in Point3(2.4 * cos(u * tau), 1.05 * sin(2 * (u * tau)), 0.6 * sin(u * tau)) }],
             symmetry: 2, tilt: 0, weaves: true))
        list.append(wire("helix", "Helix", helixLines(), tilt: 0, spin: .x, long: true))
        list.append(wire("spring", "Spring",
             [loop(160) { u in Point3((u - 0.5) * 11, sin(u * 5 * tau), cos(u * 5 * tau)) }],
             tilt: 0, spin: .x, weaves: true, long: true))
        list.append(changing("ribbon", "Ribbon", tilt: 0, spin: .x, long: true) { t in ribbon(t) })
        list.append(wire("spiral", "Spiral", spiralLines(), tilt: 0, spin: .z))
        list.append(wire("wavy", "Wavy ring",
             [loop(72) { u in Point3(1.9 * cos(u * tau), 0.5 * sin(u * 3 * tau), 1.9 * sin(u * tau)) }],
             symmetry: 3, tilt: 28))
        list.append(solid("box", "Long box",
              SolidGeometry(corners: boxCorners.map { Point3($0.x * 2.2, $0.y * 0.85, $0.z * 0.85) }, faces: boxFaces),
              symmetry: 2, tilt: 20))
        return list
    }()

    static let byKey: [String: Solid] = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })

    static func named(_ key: String) -> Solid {
        byKey[key] ?? all[0]
    }
}
