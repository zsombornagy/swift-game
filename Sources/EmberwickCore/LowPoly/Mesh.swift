typealias V3 = SIMD3<Float>

extension SIMD3 where Scalar == Float {
    @inline(__always) func dot(_ o: V3) -> Float { x * o.x + y * o.y + z * o.z }
    func cross(_ o: V3) -> V3 { V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x) }
    var length: Float { dot(self).squareRoot() }
    var unit: V3 { let l = length; return l > 0.00001 ? self * (1 / l) : V3(0, 1, 0) }
}

/// One corner of a triangle, exactly as the graphics card reads it: 32 bytes.
public struct Vertex: Sendable {
    var x: Float, y: Float, z: Float
    var nx: Float, ny: Float, nz: Float
    /// Red, green, blue and how solid it is, one byte each.
    var color: UInt32
    /// How far the wind moves it, how much it shines by itself, its `Material`, and one more that depends on that.
    var extra: UInt32
}

enum Material: UInt32 {
    case solid = 0
    /// Leans out of the way of the player.
    case grass = 1
    /// The last byte is how near the shore is.
    case water = 2
    /// Light that is added to whatever is behind it.
    case light = 3
    /// People and monsters.
    case figure = 4
    /// Lit by the side of the crown it grows on, not by the way it happens to point.
    case leaf = 5
}

/// A red, green and blue byte each, red in the lowest. Colors come from the palette, so a theme changes them here too.
struct Paint: Equatable {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    init(_ key: Character) { self.init(index: Pal.index(key)) }
    init(index: UInt8) {
        let c = Pal.baseRGB[Int(index & Pal.colorMask)]
        self.init(Float(c >> 16 & 255), Float(c >> 8 & 255), Float(c & 255))
    }
    init(_ c: RGB) { self.init(min(255, c.r * 255), min(255, c.g * 255), min(255, c.b * 255)) }
    static func ramp(_ keys: String) -> [Paint] { keys.map { Paint($0) } }
    static func * (p: Paint, k: Float) -> Paint { Paint(min(255, p.r * k), min(255, p.g * k), min(255, p.b * k)) }
    func mixed(_ o: Paint, _ t: Float) -> Paint { Paint(lerp(r, o.r, t), lerp(g, o.g, t), lerp(b, o.b, t)) }
    func packed(_ alpha: Float) -> UInt32 { UInt32(r) | UInt32(g) << 8 | UInt32(b) << 16 | UInt32(clamp(alpha, 0, 1) * 255) << 24 }
}

/// Where a part sits, which way it is turned, and how big it is.
struct Pose {
    var x = V3(1, 0, 0), y = V3(0, 1, 0), z = V3(0, 0, 1), o = V3(0, 0, 0)

    @inline(__always) func callAsFunction(_ p: V3) -> V3 {
        let a: V3 = x * p.x, b: V3 = y * p.y, c: V3 = z * p.z
        return a + b + c + o
    }
    func moved(_ dx: Float, _ dy: Float, _ dz: Float) -> Pose { var p = self; p.o = self(V3(dx, dy, dz)); return p }
    /// Around the upright axis. At 0 it looks toward the viewer, at a quarter turn to the right.
    func turned(_ a: Float) -> Pose {
        let c = cos(a), s = sin(a)
        var p = self
        p.x = x * c - z * s
        p.z = x * s + z * c
        return p
    }
    /// Forward, with the head going where the face looks.
    func pitched(_ a: Float) -> Pose {
        let c = cos(a), s = sin(a)
        var p = self
        p.y = y * c + z * s
        p.z = z * c - y * s
        return p
    }
    /// To its own left or right side.
    func rolled(_ a: Float) -> Pose {
        let c = cos(a), s = sin(a)
        var p = self
        p.x = x * c + y * s
        p.y = y * c - x * s
        return p
    }
    func scaled(_ kx: Float, _ ky: Float, _ kz: Float) -> Pose { var p = self; p.x *= kx; p.y *= ky; p.z *= kz; return p }
    func scaled(_ k: Float) -> Pose { scaled(k, k, k) }
}

/// A heap of triangles, and the tools to add more. Every face is flat and has one color, except for the ground.
///
/// One unit is one game pixel: x runs east, y up, and z south, toward the viewer.
struct Mesh {
    var vertices: [Vertex] = []
    /// Applied to whatever is added.
    var pose = Pose()
    /// How much of their own light the next faces give off, 0 to 1.
    var glow: Float = 0
    var opacity: Float = 1
    var material = Material.solid
    /// The wind takes hold of what is higher than `calm`, the more the higher up. In the units of the mesh.
    var wind: Float = 0, calm: Float = 0
    /// What sways in one piece: how far, and where in a gust it is, 1 to 255. Only for leaves, which carry that in place of their glow.
    private var piece: (sway: UInt32, gust: UInt32)?
    /// Everything turns this color, all the way at 1.
    var tint: (paint: Paint, amount: Float)?
    /// Whether it turns to glass where it hides the player. The ground does not.
    var glassy = false
    /// How thick the line around it is, 0 to 1. Never together with `glassy`.
    var outline: Float = 0
    /// The same for what is `glassy`. Thin things would be nothing but line.
    var line: Float = 1
    /// Stones have edges. Everything else that comes as a `blob` is round.
    var faceted = false
    /// Faces differ a little from one another, or large ones look like plastic.
    var grain: Float = 0.05
    private static let noise = Noise(seed: 977)

    private func packed(_ c: Paint) -> UInt32 {
        guard let tint else { return c.packed(opacity) }
        return c.mixed(tint.paint, tint.amount).packed(opacity)
    }

    private func extra(_ height: Float, _ last: Float) -> UInt32 {
        if let piece { return piece.sway | piece.gust << 8 | material.rawValue << 16 | UInt32(clamp(last, 0, 1) * 255) << 24 }
        let sway = wind > 0 ? clamp((height - calm) * wind, 0, 1) : 0
        return UInt32(sway * 255) | UInt32(glow * 255) << 8 | material.rawValue << 16 | UInt32(clamp(last, 0, 1) * 255) << 24
    }

    mutating func triangle(_ a: V3, _ b: V3, _ c: V3, _ paint: Paint) {
        let p = pose(a), q = pose(b), r = pose(c)
        face((a, b, c), (p, q, r), (q - p).cross(r - p).unit, paint)
    }

    /// With the corners as given and where they end up.
    private mutating func face(_ own: (V3, V3, V3), _ placed: (V3, V3, V3), _ n: V3, _ paint: Paint) {
        let (a, b, c) = own, (p, q, r) = placed
        var tone: Float = 1
        if grain > 0 {
            let k = vertices.count / 3
            tone = 1 + (Self.noise.cell(k, Int(a.x * 3)) - 0.5) * 2 * grain
        }
        let color = packed(paint * tone), last: Float = glassy ? 0.51 + 0.49 * line : outline
        vertices.append(Vertex(x: p.x, y: p.y, z: p.z, nx: n.x, ny: n.y, nz: n.z, color: color, extra: extra(a.y, last)))
        vertices.append(Vertex(x: q.x, y: q.y, z: q.z, nx: n.x, ny: n.y, nz: n.z, color: color, extra: extra(b.y, last)))
        vertices.append(Vertex(x: r.x, y: r.y, z: r.z, nx: n.x, ny: n.y, nz: n.z, color: color, extra: extra(c.y, last)))
    }

    /// One corner by itself, for what fades from one to the next.
    mutating func corner(_ a: V3, _ paint: Paint, alpha: Float, last: Float = 0) {
        let p = pose(a)
        vertices.append(Vertex(x: p.x, y: p.y, z: p.z, nx: 0, ny: 1, nz: 0, color: paint.packed(alpha), extra: extra(a.y, last)))
    }

    /// A corner of a surface that looks round instead of made of faces.
    typealias Soft = (at: V3, normal: V3, paint: Paint)

    mutating func soft(_ a: Soft, _ b: Soft, _ c: Soft) {
        for v in [a, b, c] {
            vertices.append(Vertex(x: v.at.x, y: v.at.y, z: v.at.z, nx: v.normal.x, ny: v.normal.y, nz: v.normal.z, color: packed(v.paint), extra: extra(v.at.y, glassy ? 0.51 + 0.49 * line : outline)))
        }
    }

    mutating func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3, _ paint: Paint) {
        triangle(a, b, c, paint)
        triangle(a, c, d, paint)
    }

    /// From one corner to the opposite one. `taper` narrows the top.
    mutating func box(_ a: V3, _ b: V3, _ paint: Paint, top: Paint? = nil, taper: Float = 0) {
        let t = taper
        let p = [V3(a.x, a.y, a.z), V3(b.x, a.y, a.z), V3(b.x, a.y, b.z), V3(a.x, a.y, b.z),
                 V3(a.x + t, b.y, a.z + t), V3(b.x - t, b.y, a.z + t), V3(b.x - t, b.y, b.z - t), V3(a.x + t, b.y, b.z - t)]
        quad(p[4], p[7], p[6], p[5], top ?? paint)
        quad(p[3], p[2], p[6], p[7], paint)
        quad(p[1], p[0], p[4], p[5], paint)
        quad(p[2], p[1], p[5], p[6], paint)
        quad(p[0], p[3], p[7], p[4], paint)
        quad(p[0], p[1], p[2], p[3], paint)
    }

    /// The same, by its middle and how far it reaches.
    mutating func block(_ c: V3, _ half: V3, _ paint: Paint, top: Paint? = nil, taper: Float = 0) { box(c - half, c + half, paint, top: top, taper: taper) }

    /// Upright, round, and as wide as wanted at both ends: posts, cones, robes. Open at the bottom.
    mutating func post(_ x: Float, _ z: Float, from y0: Float, to y1: Float, _ r0: Float, _ r1: Float, sides: Int = 6, _ paint: Paint,
                       top: Paint? = nil, spin: Float = 0) {
        func ring(_ k: Int, _ r: Float, _ y: Float) -> V3 {
            let a = Float(k) / Float(sides) * 2 * .pi + spin
            return V3(x + sin(a) * r, y, z + cos(a) * r)
        }
        for k in 0..<sides {
            let a = ring(k, r0, y0), b = ring(k + 1, r0, y0), c = ring(k + 1, r1, y1), d = ring(k, r1, y1)
            if r1 < 0.01 { triangle(a, b, c, paint) } else if r0 < 0.01 { triangle(a, c, d, paint) } else { quad(a, b, c, d, paint) }
            if r1 >= 0.01 { triangle(d, c, V3(x, y1, z), top ?? paint) }
        }
    }

    /// A beam from one point to another.
    mutating func beam(_ a: V3, _ b: V3, _ r0: Float, _ r1: Float, sides: Int = 5, _ paint: Paint) {
        let along = (b - a).unit, side = (abs(along.y) > 0.9 ? V3(1, 0, 0) : V3(0, 1, 0)).cross(along).unit, up = along.cross(side)
        func ring(_ k: Int, _ r: Float, _ o: V3) -> V3 {
            let t = (Float(k) + 0.5) / Float(sides) * 2 * .pi
            let out: V3 = side * cos(t) + up * sin(t)
            return o + out * r
        }
        for k in 0..<sides {
            let p = ring(k, r0, a), q = ring(k + 1, r0, a), r = ring(k + 1, r1, b), s = ring(k, r1, b)
            quad(p, q, r, s, paint)
            triangle(s, r, b, paint)
            triangle(q, p, a, paint)
        }
    }

    /// Ellipsoids by their middle and how far they reach.
    typealias Ball = (at: V3, reach: V3)

    /// A lumpy ball: treetops, stones, heads. The ramp runs from the darkest, below, to the lightest, on top. `detail` is how many parts
    /// every edge of the twenty triangles is cut into. Faces inside one of `others` are left out.
    mutating func blob(_ c: V3, _ r: V3, _ ramp: [Paint], seed: Int = 0, lumps: Float = 0.15, detail: Int = 3, others: [Ball] = []) {
        let ball = Self.spheres[detail - 1]
        // Broad lumps from the twelve corners it is made of, and small ones on top.
        var broad: [Float] = []
        for k in 0..<12 { broad.append((Self.noise.cell(k, seed + 700) - 0.5) * 2 * lumps) }
        var places: [V3] = [], placed: [V3] = [], buried: [Bool] = [], normals: [V3] = [], tones: [Paint] = []
        places.reserveCapacity(ball.points.count)
        placed.reserveCapacity(ball.points.count)
        for (k, p) in ball.points.enumerated() {
            let fine = detail == 1 ? 0 : (Self.noise.cell(k, seed + 300) - 0.5) * lumps * 0.75
            let a = broad[p.corners.0] * p.shares.x, b = broad[p.corners.1] * p.shares.y, d = broad[p.corners.2] * p.shares.z
            let place: V3 = c + p.at * r * (1 + a + b + d + fine)
            places.append(place)
            placed.append(pose(place))
            let out: V3 = p.at / r
            normals.append((pose(out) - pose.o).unit)
            let t = clamp((p.at.y + 1) / 2 + Self.noise.cell(k, seed) * 0.14 - 0.07, 0, 0.999) * Float(ramp.count) - 0.5
            let low = max(0, Int(t)), high = min(ramp.count - 1, low + 1)
            tones.append(ramp[low].mixed(ramp[high], clamp(t - Float(low), 0, 1)))
            if !others.isEmpty {
                buried.append(others.contains { o in
                    let q: V3 = (place - o.at) / o.reach
                    return q.dot(q) < 0.55
                })
            }
        }
        var i = 0
        while i < ball.faces.count {
            let a = ball.faces[i], b = ball.faces[i + 1], d = ball.faces[i + 2]
            i += 3
            if !others.isEmpty && buried[a] && buried[b] && buried[d] { continue }
            // The viewer never turns, so they never see what faces down and away from them. The sun does not need it either.
            let p = placed[a], q = placed[b], s = placed[d], n = (q - p).cross(s - p).unit
            if n.y < -0.3 && n.dot(LowPolyRenderer.back) < -0.3 { continue }
            if faceted {
                let up = (ball.points[a].at.y + ball.points[b].at.y + ball.points[d].at.y) / 3, wobble = Self.noise.cell(i, seed) * 0.18 - 0.09
                face((places[a], places[b], places[d]), (p, q, s), n, ramp[Int(clamp((up + 1) / 2 + wobble, 0, 0.999) * Float(ramp.count))])
                continue
            }
            for j in [a, b, d] {
                let v = placed[j], m = normals[j]
                vertices.append(Vertex(x: v.x, y: v.y, z: v.z, nx: m.x, ny: m.y, nz: m.z, color: packed(tones[j]), extra: extra(places[j].y, glassy ? 0.51 + 0.49 * line : outline)))
            }
        }
    }

    mutating func blob(_ c: V3, _ r: Float, _ ramp: [Paint], seed: Int = 0, lumps: Float = 0.15, detail: Int = 3) {
        blob(c, V3(r, r, r), ramp, seed: seed, lumps: lumps, detail: detail)
    }

    /// Several that grow into one another.
    mutating func cluster(_ parts: [(Ball, [Paint])], seed: Int, lumps: Float, detail: Int = 3) {
        for (k, p) in parts.enumerated() {
            var others: [Ball] = []
            for (j, o) in parts.enumerated() where j != k { others.append(o.0) }
            blob(p.0.at, p.0.reach, p.1, seed: seed + k, lumps: lumps, detail: detail, others: others)
        }
    }

    /// A crown of leaves: a dark inside, and many small leaves on it that stick out at the rim. `size` is how long one is.
    mutating func crown(_ parts: [(Ball, [Paint])], seed: Int, size: Float = 4.6) {
        var low = parts[0].0.at - parts[0].0.reach, high = parts[0].0.at + parts[0].0.reach
        for p in parts { low = pointwiseMin(low, p.0.at - p.0.reach); high = pointwiseMax(high, p.0.at + p.0.reach) }
        let middle = (low + high) * 0.5, half = (high - low) * 0.5
        let was = material
        let drawn = line
        material = .leaf
        // Loose leaves would be a scribble.
        line *= 0.35
        for (k, (ball, ramp)) in parts.enumerated() {
            blob(ball.at, ball.reach * 0.88, [ramp[0] * 0.62, ramp[0] * 0.80, ramp[min(1, ramp.count - 1)] * 0.85], seed: seed + k, lumps: 0.12, detail: 2)
            let r = ball.reach, n = max(16, Int((r.x * r.y + r.y * r.z + r.z * r.x) * 4.19 / (size * size * 0.50)))
            for j in 0..<n {
                // Evenly around a ball, and then a little off.
                let h = Mesh.scatter(seed * 31 + k * 7 + 5, j), h1 = Float(h & 255) / 255, h2 = Float(h >> 8 & 255) / 255, h3 = Float(h >> 16 & 255) / 255
                let y = 1 - 2 * (Float(j) + 0.5) / Float(n)
                guard y > -0.75 else { continue }
                let a = Float(j) * 2.399963 + h1 * 0.5, flat = (1 - y * y).squareRoot(), dir = V3(sin(a) * flat, y, cos(a) * flat)
                let p: V3 = ball.at + dir * r * (0.90 + h2 * 0.16)
                var buried = false
                for (i, o) in parts.enumerated() where i != k {
                    let q: V3 = (p - o.0.at) / o.0.reach
                    if q.dot(q) < 0.72 { buried = true }
                }
                if buried { continue }
                let out = (dir / r).unit, placedOut = (pose(out) - pose.o).unit
                if placedOut.dot(LowPolyRenderer.back) < -0.45 { continue }
                // It hangs: outward, down, and a little to one side.
                let side = out.cross(abs(out.y) > 0.95 ? V3(1, 0, 0) : V3(0, 1, 0)).unit, down = side.cross(out)
                let turn = (h3 - 0.5) * 3.4, flow: V3 = down * -cos(turn) + side * sin(turn)
                let along: V3 = (flow + out * (0.15 + 0.55 * h1)).unit, across = along.cross(out).unit
                let long = size * (0.75 + 0.5 * h2), wide = long * 0.36
                let round = ((p - middle) / half + out * 0.7).unit, normal = (pose(round) - pose.o).unit
                let t = clamp(((p.y - low.y) / (high.y - low.y)) * 0.80 + h3 * 0.32 - 0.06, 0, 0.999)
                let tone = packed(ramp[Int(t * Float(ramp.count))] * (0.90 + 0.18 * h1))
                let foot = p - along * (long * 0.4), tip = p + along * (long * 0.6), l = p - across * wide, m = p + across * wide
                for v in [foot, l, tip, foot, tip, m] {
                    let w = pose(v)
                    vertices.append(Vertex(x: w.x, y: w.y, z: w.z, nx: normal.x, ny: normal.y, nz: normal.z, color: tone, extra: extra(v.y, glassy ? 0.51 + 0.49 * line : outline)))
                }
            }
        }
        material = was
        line = drawn
    }

    /// A crown of smooth clumps, each with a scalloped edge below. They have to be as deep as they are wide.
    ///
    /// The viewer never turns, so every clump is a dome that faces them, with most corners where its edge is seen.
    mutating func clumps(_ balls: [Ball], _ ramp: [Paint], seed: Int) {
        let was = material, right = LowPolyRenderer.right, up = LowPolyRenderer.up, back = LowPolyRenderer.back
        let scale = (pose(V3(1, 0, 0)) - pose.o).length, last = ramp[ramp.count - 1]
        let shades = [ramp[0] * 0.34, ramp[0] * 0.46, ramp[0] * 0.75, ramp[1] * 0.92, ramp[2], last, last]
        var placed: [Ball] = []
        for b in balls { placed.append((pose(b.at), b.reach * scale)) }
        material = .leaf
        for (k, ball) in placed.enumerated() {
            // A smooth shape that the wind bends looks like jelly. Neighbors follow one another, since gusts travel.
            let turns = (ball.at.x * 0.03 + ball.at.z * 0.016) / (2 * .pi)
            piece = (UInt32(clamp((balls[k].at.y - calm) * wind, 0, 1) * 255), 1 + UInt32((turns - turns.rounded(.down)) * 254))
            let h = Mesh.scatter(seed, k), lobes = 5 + (h & 1), n = lobes * 4, spin = Float(h >> 4 & 63) / 10
            var corners: [(soft: Soft, buried: Bool)] = []
            func add(_ away: Float, _ turn: Float, _ scallop: Float) {
                let a = turn * 2 * .pi, high = sin(a), flat: V3 = right * cos(a) + up * high
                let dir: V3 = back * cos(away) + flat * sin(away)
                // Bumps that meet in a crease. There are none on top.
                let bump = abs(sin(turn * Float(lobes) * .pi)), low = smoothstep(0.55, -0.15, high)
                let far = 0.97 + scallop * (low * (bump * 0.26 - 0.10) + 0.05 * sin(a * 2 + spin))
                let at: V3 = ball.at + dir * ball.reach * far
                let t = clamp((dir.y + 1) / 2 - scallop * low * 0.34, 0, 0.999) * Float(shades.count - 1), j = Int(t)
                let buried = placed.enumerated().contains { i, o in
                    let q: V3 = (at - o.at) / o.reach
                    return i != k && q.dot(q) < 0.82
                }
                corners.append(((at, (dir / ball.reach).unit, shades[j].mixed(shades[j + 1], t - Float(j))), buried))
            }
            func face(_ a: Int, _ b: Int, _ c: Int) {
                if corners[a].buried && corners[b].buried && corners[c].buried { return }
                soft(corners[a].soft, corners[b].soft, corners[c].soft)
            }
            // The middle, a ring of half as many corners, one nearly at the edge, the edge, and a point behind it all for the shadow.
            let half = n / 2, inner = 1, outer = 1 + half, edge = outer + n, behind = edge + n
            add(0, 0, 0)
            for j in 0..<half { add(0.62, Float(j) / Float(half), 0) }
            for j in 0..<n { add(1.12, Float(j) / Float(n), 0.45) }
            for j in 0..<n { add(1.57, Float(j) / Float(n), 1) }
            add(.pi, 0, 0)
            for j in 0..<half {
                let next = (j + 1) % half, o = j * 2
                face(0, inner + j, inner + next)
                face(inner + j, outer + o, outer + o + 1)
                face(inner + j, outer + o + 1, inner + next)
                face(inner + next, outer + o + 1, outer + (o + 2) % n)
            }
            for j in 0..<n {
                let next = (j + 1) % n
                face(outer + j, edge + j, edge + next)
                face(outer + j, edge + next, outer + next)
            }
            for j in 0..<half { face(edge + j * 2, behind, edge + (j * 2 + 2) % n) }
        }
        material = was
        piece = nil
    }

    /// An outline in x and y, drawn out along z: gables and roofs. The outline runs counterclockwise and bulges outward.
    mutating func prism(_ outline: [V3], from z0: Float, to z1: Float, _ paint: Paint, ends: Paint? = nil) {
        func at(_ k: Int, _ z: Float) -> V3 { let p = outline[k % outline.count]; return V3(p.x, p.y, z) }
        for k in outline.indices { quad(at(k, z1), at(k, z0), at(k + 1, z0), at(k + 1, z1), paint) }
        for k in 1..<(outline.count - 1) {
            triangle(at(0, z1), at(k, z1), at(k + 1, z1), ends ?? paint)
            triangle(at(0, z0), at(k + 1, z0), at(k, z0), ends ?? paint)
        }
    }

    /// A soft glow that always faces the viewer. Belongs in a mesh of light.
    mutating func halo(_ c: V3, _ r: Float, _ paint: Paint, _ strength: Float, right: V3, up: V3) {
        let before = material, n = 16
        material = .light
        for k in 0..<n {
            let a = Float(k) / Float(n) * 2 * .pi, b = Float(k + 1) / Float(n) * 2 * .pi
            let p: V3 = right * cos(a) + up * sin(a), q: V3 = right * cos(b) + up * sin(b)
            corner(c, paint, alpha: strength)
            corner(c + p * r, paint, alpha: 0)
            corner(c + q * r, paint, alpha: 0)
        }
        material = before
    }

    /// Twenty triangles around a ball, and the same with every edge cut into two, three and four.
    private struct Sphere {
        /// Each lies between three of the twelve corners.
        var points: [(at: V3, corners: (Int, Int, Int), shares: V3)] = []
        var faces: [Int] = []

        init(_ n: Int) {
            let t: Float = 1.618034
            let corners = [V3(-1, t, 0), V3(1, t, 0), V3(-1, -t, 0), V3(1, -t, 0), V3(0, -1, t), V3(0, 1, t),
                           V3(0, -1, -t), V3(0, 1, -t), V3(t, 0, -1), V3(t, 0, 1), V3(-t, 0, -1), V3(-t, 0, 1)].map { $0.unit }
            let twenty = [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
                          3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
            for f in 0..<20 {
                let a = twenty[f * 3], b = twenty[f * 3 + 1], c = twenty[f * 3 + 2]
                var rows: [[Int]] = []
                for i in 0...n {
                    var row: [Int] = []
                    for j in 0...i {
                        let shares = V3(Float(n - i), Float(i - j), Float(j)) * (1 / Float(n))
                        let p: V3 = corners[a] * shares.x + corners[b] * shares.y + corners[c] * shares.z
                        let at = p.unit
                        // Neighbors share the points on their edge, or there would be cracks.
                        if let same = points.firstIndex(where: { ($0.at - at).length < 0.01 }) { row.append(same); continue }
                        row.append(points.count)
                        points.append((at, (a, b, c), shares))
                    }
                    rows.append(row)
                }
                for i in 0..<n {
                    for j in 0...i {
                        faces += [rows[i][j], rows[i + 1][j], rows[i + 1][j + 1]]
                        if j < i { faces += [rows[i][j], rows[i + 1][j + 1], rows[i][j + 1]] }
                    }
                }
            }
        }
    }
    private static let spheres = [Sphere(1), Sphere(2), Sphere(3), Sphere(4)]
}
