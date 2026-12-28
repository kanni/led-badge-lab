import Foundation

/// Where one copy of the shape is at a moment: its rotation, centre and scale.
struct SolidPose {
    let a: Double, b: Double, d: Double, e: Double, h: Double, i: Double
    var x: Double
    var y: Double
    var k: Double
    var z: Double

    func turn(_ p: Point3) -> Point3 {
        let x1 = p.x * a + p.z * b
        var z1 = p.z * a - p.x * b
        let y1 = p.y * d - z1 * e
        z1 = p.y * e + z1 * d
        return Point3(x1 * h - y1 * i, x1 * i + y1 * h, z1)
    }
}

/// One copy of the shape in LED units.
struct SolidCopy {
    struct Line {
        let a: Point3
        let b: Point3
        let far: Bool
    }

    struct Face {
        let points: [Point3]
        let light: Double
    }

    struct Curve {
        let points: [Point3]
        let far: [Bool]
        let isRim: Bool
    }

    var lines: [Line] = []
    var faces: [Face] = []
    var curves: [Curve] = []
    let pose: SolidPose
    let radius: Double
}

enum SolidRender {
    private static let W = Double(Badge.width)
    private static let tau = JS.tau

    /// In a flight or orbit each copy ends where the next one began, which makes the loop calm.
    static func pose(_ p: SolidSettings, _ t: Double, _ copy: Int) -> SolidPose {
        let s = p.solid
        let g = tau / 360
        let c = Double(copy), num = Double(p.num)
        let u = JS.md((t + c) / num, 1)
        var o: Double = c * p.off * g
        if p.go == 5 { o = 0 } else if p.go == 4 { o = u * num * p.off * g }
        let q = tau * t
        let sides = p.short ? (s.symmetry ?? 1) : 1
        let ry = p.ry * g + q * Double(p.sy) / sides + o + p.swing * g * sin(q)
        let rx = p.rx * g + q * Double(p.sx) - p.sway * g * cos(q) + p.wob * g * sin(q)
        let rz = p.rz * g + (p.go == 4 ? tau * u : q) * Double(p.sz) + p.wob * g * cos(q)

        let span = W / num
        let wd = p.size * JS.max(1, p.wide)
        let room = JS.max(0, span / 2 - wd * 1.4)
        var x = span * (c + 0.5)
        var y = 5.0
        var k = 1 - p.pulse * (0.5 - 0.5 * cos(q))
        var z = 0.0
        if p.go == 1 { x += room * sin(q) }
        if p.go == 2 {
            let e = W + wd * 3.4
            x = JS.md(x + e * t, e) - wd * 1.7
        }
        if p.go == 3 { y += 1.3 * sin(tau * (t + c / num)) }
        if p.go == 4 {
            x = W / 2
            k *= 0.1 * pow(150, u)
            z = -k
        }
        if p.go == 5 {
            let angle = tau * u
            z = cos(angle)
            x = W / 2 - 0.5 + (W / 2 - wd * 1.7) * sin(angle)
            y += 0.6 * -z
            k *= 1 / (1.18 + 0.28 * z)
        }
        return SolidPose(a: cos(ry), b: sin(ry), d: cos(rx), e: sin(rx), h: cos(rz), i: sin(rz), x: x, y: y, k: k, z: z)
    }

    private static let hidden = 1e-6

    /// The copies of the shape at a moment, far ones first.
    static func project(_ p: SolidSettings, _ t: Double) -> [SolidCopy] {
        let s0 = p.solid
        let geometry = s0.animated?(t) ?? s0.geometry
        let faces: [SolidFace]? = s0.animated != nil
            ? (geometry.faces != nil ? Solid.outward(geometry) : nil)
            : s0.faces
        var out: [SolidCopy] = []
        for c in 0..<max(p.num, 0) {
            let q = pose(p, t, c)
            let radius = p.size * q.k
            func place(_ v: Point3) -> Point3 {
                let r = q.turn(Point3(v.x * p.wide, v.y, v.z))
                let k = 1 / (1 + p.persp * r.z)
                return Point3(q.x + r.x * radius * k, q.y + r.y * radius * k, r.z)
            }
            var copy = SolidCopy(pose: q, radius: radius)
            if let faces = faces {
                let placed = geometry.corners.map(place)
                var edgeKeys: [Int] = []
                var edgeSeen: [Int: Bool] = [:]
                for f in faces {
                    let n = q.turn(Point3(f.normal.x / p.wide, f.normal.y, f.normal.z))
                    let m = q.turn(Point3(f.middle.x * p.wide, f.middle.y, f.middle.z))
                    let rawLength = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
                    let length = rawLength != 0 ? rawLength : 1
                    let seen = n.z + p.persp * (n.x * m.x + n.y * m.y + n.z * m.z) < -hidden
                    if seen {
                        let light = JS.max(0, (-0.45 * n.x - 0.65 * n.y - 0.6 * n.z) / length)
                        copy.faces.append(SolidCopy.Face(points: f.corners.map { placed[$0] }, light: light))
                    }
                    for (index, a) in f.corners.enumerated() {
                        let b = f.corners[(index + 1) % f.corners.count]
                        let key = min(a, b) * 100 + max(a, b)
                        if let known = edgeSeen[key] {
                            edgeSeen[key] = known || seen
                        } else {
                            edgeSeen[key] = seen
                            edgeKeys.append(key)
                        }
                    }
                }
                for key in edgeKeys {
                    copy.lines.append(SolidCopy.Line(a: placed[key / 100], b: placed[key % 100], far: !(edgeSeen[key] ?? false)))
                }
            }
            for line in geometry.lines {
                let points = line.map(place)
                let far = points.map { pt in
                    s0.isBall && pt.z > 0.02 && hypot((pt.x - q.x) / p.wide, pt.y - q.y) < radius * 0.98
                }
                copy.curves.append(SolidCopy.Curve(points: points, far: far, isRim: false))
            }
            if s0.isBall {
                let rim = Solid.loop(48) { u in
                    Point3(q.x + radius * p.wide * cos(u * tau), q.y + radius * sin(u * tau), 0)
                }
                copy.curves.append(SolidCopy.Curve(points: rim, far: [], isRim: true))
            }
            if s0.isFlat, let outline = copy.curves.first {
                copy.faces.append(SolidCopy.Face(points: outline.points, light: 1))
            }
            out.append(copy)
        }
        // A stable sort, like the one in JavaScript.
        return out.enumerated().sorted { l, r in
            l.element.pose.z != r.element.pose.z ? l.element.pose.z > r.element.pose.z : l.offset < r.offset
        }.map { $0.element }
    }

    private static func inside(_ p: [(Double, Double)], _ x: Double, _ y: Double) -> Bool {
        var result = false
        var j = p.count - 1
        for i in 0..<p.count {
            let (a, b) = p[i]
            let (c, d) = p[j]
            if (b > y) != (d > y) && x < (c - a) * (y - b) / (d - b) + a {
                result.toggle()
            }
            j = i
        }
        return result
    }

    /// Each lit LED also covers its eight neighbours.
    static func halo(_ a: Frame) -> Frame {
        var out = Frame(repeating: 0, count: a.count)
        for x in 0..<a.count {
            let q = a[x] | (x > 0 ? a[x - 1] : 0) | (x + 1 < a.count ? a[x + 1] : 0)
            out[x] = (q | q << 1 | q >> 1) & Badge.allRows
        }
        return out
    }

    private static func rd(_ v: Double) -> Double {
        JS.round(v + 1e-5)
    }

    /// The lit LEDs, and the LEDs the shape covers.
    static func raster(_ p: SolidSettings, _ t: Double) -> (on: Frame, mask: Frame) {
        let width = Badge.width, height = Badge.height
        var on = Frame(repeating: 0, count: width)
        var mask = Frame(repeating: 0, count: width)
        let s = p.solid
        let solid = p.fill == 1 && s.canFill

        for o in project(p, t) {
            var me = Frame(repeating: 0, count: width)
            var mk = Frame(repeating: 0, count: width)
            let weave = s.weaves && p.back == 0
            var depth: [Int: Double] = [:]
            let cx = rd(o.pose.x), cy = rd(o.pose.y)

            func snap(_ pt: Point3) -> (Double, Double) {
                (cx + rd(pt.x - o.pose.x), cy + rd(pt.y - o.pose.y))
            }
            func snapXY(_ px: Double, _ py: Double) -> (Double, Double) {
                (cx + rd(px - o.pose.x), cy + rd(py - o.pose.y))
            }
            func put(_ x: Double, _ y: Double, _ z: Double) {
                guard x >= 0 && x < Double(width) && y >= 0 && y < Double(height) else { return }
                let xi = Int(x), yi = Int(y)
                me[xi] |= 1 << UInt16(yi)
                if weave {
                    let key = xi * 16 + yi
                    if let known = depth[key], known < z { return }
                    depth[key] = z
                }
            }

            if o.radius < 120 {
                for f in o.faces {
                    let poly = f.points.map { snap($0) }
                    var low = Double(width), high = -1.0
                    for q in poly {
                        low = JS.min(low, q.0)
                        high = JS.max(high, q.0)
                    }
                    let from = JS.max(0, low), to = JS.min(Double(width - 1), high)
                    guard from.isFinite && to.isFinite && from <= to else { continue }
                    for x in Int(from)...Int(to) {
                        for y in 0..<height where inside(poly, Double(x) + 0.01, Double(y) + 0.01) {
                            mk[x] |= 1 << UInt16(y)
                            let threshold: Double = (Badge.bayer[(y & 3) * 4 + (x & 3)] + 0.5) / 16
                            let shade: Double = 0.12 + 0.8 * f.light
                            if solid && (s.isFlat || shade > threshold) {
                                me[x] |= 1 << UInt16(y)
                            }
                        }
                    }
                }
            }

            if s.isBall {
                let ex = o.pose.turn(Point3(1, 0, 0)), ey = o.pose.turn(Point3(0, 1, 0)), ez = o.pose.turn(Point3(0, 0, 1))
                for x in 0..<width {
                    for y in 0..<height {
                        let u = (Double(x) - cx) / (o.radius * p.wide)
                        let v = (Double(y) - cy) / o.radius
                        let z = 1 - u * u - v * v
                        guard z > 0 else { continue }
                        mk[x] |= 1 << UInt16(y)
                        if solid {
                            let pz = -z.squareRoot()
                            let w0 = ex.x * u + ex.y * v + ex.z * pz
                            let w1 = ey.x * u + ey.y * v + ey.z * pz
                            let w2 = ez.x * u + ez.y * v + ez.z * pz
                            let band: Double = (atan2(w2, w0) / tau * 8 + 8).rounded(.down)
                            let stripe: Double = w1 > 0 ? band + 1 : band
                            if stripe.isFinite && Int(stripe) & 1 != 0 {
                                me[x] |= 1 << UInt16(y)
                            }
                        }
                    }
                }
            }

            func segment(_ p0: (Double, Double), _ p1: (Double, Double), skip: Bool) {
                var a = p0, b = p1
                if a.0 > b.0 || (a.0 == b.0 && a.1 > b.1) { swap(&a, &b) }
                let n = JS.max(JS.max(abs(b.0 - a.0), abs(b.1 - a.1)), 1)
                guard n.isFinite && n <= 400 else { return }
                let steps = Int(n)
                for i in 0...steps where !skip || i % 2 == 0 {
                    let f = Double(i)
                    put(rd(a.0 + (b.0 - a.0) * f / n), rd(a.1 + (b.1 - a.1) * f / n), 0)
                }
            }

            for line in o.lines where !line.far || (p.back != 0 && !solid) {
                segment(snap(line.a), snap(line.b), skip: line.far && p.back == 1)
            }

            for curve in o.curves {
                if solid && s.isBall && !curve.isRim && curve.far.contains(true) && p.shape != "saturn" { continue }
                var k = 0
                guard curve.points.count > 1 else { continue }
                for i in 1..<curve.points.count {
                    let far = i < curve.far.count ? curve.far[i] : false
                    if far {
                        if p.back == 0 { continue }
                        if p.back == 1 {
                            let dash = (k >> 1) % 2
                            k += 1
                            if dash != 0 { continue }
                        }
                    }
                    let a = curve.points[i - 1], b = curve.points[i]
                    let length = 2 * hypot(b.x - a.x, b.y - a.y)
                    guard !length.isNaN else { continue }
                    let n = JS.max(1, JS.min(60, length.rounded(.up)))
                    for j in 0...Int(n) {
                        let f = Double(j)
                        let q = snapXY(a.x + (b.x - a.x) * f / n, a.y + (b.y - a.y) * f / n)
                        put(q.0, q.1, a.z)
                    }
                }
            }

            if weave {
                // Where the line passes behind itself, leave a gap.
                for (key, z) in depth {
                    for d in [-17, -16, -15, -1, 1, 15, 16, 17] {
                        if let other = depth[key + d], other < z - 0.55 {
                            me[key >> 4] &= ~(UInt16(1) << UInt16(key & 15))
                            break
                        }
                    }
                }
            }

            var cover = Frame(repeating: 0, count: width)
            for x in 0..<width { cover[x] = me[x] | mk[x] }
            cover = halo(cover)
            if p.num > 1 && (p.go != 4 || solid) {
                for x in 0..<width { on[x] &= ~cover[x] }
            }
            for x in 0..<width {
                on[x] |= me[x]
                mask[x] |= mk[x]
            }
        }
        return (on, mask)
    }

    /// The largest size that keeps the top and bottom row dark.
    static func fit(_ o: SolidSettings) -> Double {
        var p = o
        p.num = o.go == 5 ? o.num : 1
        p.pulse = 0
        p.go = o.go == 4 ? 0 : o.go
        var s = 5.0
        while s > 1.5 {
            p.size = JS.fixed(s, 2)
            var ok = true
            for n in 0..<20 {
                let frame = raster(p, Double(n) / 20).on
                if frame.contains(where: { $0 & 1025 != 0 }) {
                    ok = false
                    break
                }
            }
            if ok { return p.size }
            s -= 0.1
        }
        return 1.5
    }
}
