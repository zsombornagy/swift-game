/// Trees, stones and everything else that grows or lies around. The species and their shares are those of the pixel art, and
/// so are the sizes, since the game knows how wide a trunk is.
///
/// Everything stands at the origin of the mesh's pose.
extension Mesh {
    mutating func tree(_ p: Prop) {
        let v = p.look % 12, seed = p.look & 1023
        let full = pose
        pose = pose.turned(Float(p.look % 628) / 100)
        let k: Float = 0.92 + Float(p.look >> 5 & 15) * 0.012
        pose = pose.scaled(k)
        wind = 0.011
        calm = 12
        switch p.biome {
        case .meadow:
            switch v {
            case 0...3: broadleaf(Paint.ramp(["GhwH", "Ghwl", "Gh2H", "hwHl"][v]), seed, clumps: true)
            case 4, 5: broadleaf(Paint.ramp("Ghwl"), seed, fruit: Paint(v == 4 ? "R" : "W"), clumps: true)
            case 6, 7: oak(Paint.ramp(v == 6 ? "GhwH" : "Gh2H"), seed, clumps: true)
            case 8, 9: birch(Paint.ramp("hwHl"), seed, clumps: true)
            case 10: poplar(Paint.ramp("GhwH"), seed)
            default: sapling(Paint.ramp("hwHl"), seed, clumps: true)
            }
        case .autumn:
            switch v {
            case 0...5: broadleaf(Paint.ramp(["roOy", "RPOy", "aAey", "roOe", "rRPO", "oOyY"][v]), seed)
            case 6, 7: oak(Paint.ramp(v == 6 ? "roOy" : "aAey"), seed)
            case 8, 9: birch(Paint.ramp(v == 8 ? "oOyY" : "AeyY"), seed)
            case 10: sapling(Paint.ramp("roOy"), seed)
            default: bare(Paint("d"), Paint("b"), Paint.ramp("oO"), seed)
            }
        case .fen:
            switch v {
            case 0...5: willow(Paint.ramp(["mMqQ", "GMqQ", "mGMq", "mMqQ", "GMqQ", "MqQe"][v]), seed)
            case 6, 7: oak(Paint.ramp("mMqQ"), seed)
            case 8: sapling(Paint.ramp("mMqQ"), seed)
            default: bare(Paint("k"), Paint("n"), Paint.ramp("Mq"), seed)
            }
        case .snow:
            switch v {
            case 0...5: pine(seed, snow: true, 1)
            case 6, 7: pine(seed, snow: false, 1)
            case 8, 9: pine(seed, snow: true, 0.68)
            case 10: birch(Paint.ramp("xXXW"), seed)
            default: bare(Paint("d"), Paint("b"), Paint.ramp("XW"), seed)
            }
        }
        wind = 0
        pose = full
    }

    private mutating func trunk(_ r: Float, _ high: Float, _ paint: Paint = Paint("b")) {
        post(0, 0, from: -3, to: 4, r * 1.6, r, sides: 9, paint)
        post(0, 0, from: 4, to: high, r, r * 0.7, sides: 9, paint)
    }

    /// Clumps of leaves around the trunk, all at one height: how many, how far out, and how wide and high each is.
    private struct Ring {
        let n: Int, y: Float, out: Float, wide: Float, high: Float, lift: Float, flat: Float
        /// Every other one is higher by `lift`. `flat` squeezes the ring from front to back.
        init(_ n: Int, _ y: Float, _ out: Float, _ wide: Float, _ high: Float, lift: Float = 0, flat: Float = 1) {
            (self.n, self.y, self.out, self.wide, self.high, self.lift, self.flat) = (n, y, out, wide, high, lift, flat)
        }
    }

    /// A crown of them, from the top down.
    private mutating func heap(_ rings: [Ring], _ ramp: [Paint], _ seed: Int, size: Float, at: V3 = V3(0, 0, 0)) {
        var parts: [(Ball, [Paint])] = []
        for (j, r) in rings.enumerated() {
            for k in 0..<r.n {
                let a = (Float(k) + Float(j) * 0.25) * 2 * .pi / Float(r.n), big = 0.96 + Float((seed >> (j + k)) & 3) * 0.05
                let place = V3(sin(a) * r.out, r.y + Float(k % 2) * r.lift, cos(a) * r.out * r.flat)
                parts.append(((at + place, V3(r.wide, r.high, r.wide) * big), ramp))
            }
        }
        crown(parts, seed: seed, size: size, clumps: true)
    }

    private mutating func broadleaf(_ ramp: [Paint], _ seed: Int, fruit: Paint? = nil, clumps: Bool = false) {
        trunk(3, 22)
        if clumps {
            heap([Ring(1, 41, 0, 7.8, 6.6), Ring(3, 34.5, 6.2, 7.8, 6.6), Ring(5, 26.5, 8.5, 7.6, 6.8, lift: 2)], ramp, seed, size: 4.2)
        } else {
            let light = Array(ramp.dropFirst())
            crown([((V3(0, 29, 0), V3(14, 11.5, 14)), ramp), ((V3(-3, 38, 2), V3(10.5, 9, 10.5)), light), ((V3(8, 27, 6), V3(8, 7, 8)), ramp),
                     ((V3(-9, 28, 6), V3(6.5, 6, 6.5)), ramp)], seed: seed)
        }
        guard let fruit else { return }
        for k in 0..<9 {
            let a = Float(k) * 2.4, h = Float((k * 5) % 9), out: Float = clumps ? 15.4 - h * 0.15 : 13.6
            blob(V3(sin(a) * out, 24 + h * 1.6, cos(a) * out), 1.5, [fruit * 0.85, fruit], lumps: 0, detail: 1)
        }
    }

    private mutating func oak(_ ramp: [Paint], _ seed: Int, clumps: Bool = false) {
        trunk(4.2, 24)
        beam(V3(0, 18, 0), V3(-12, 30, 2), 2, 1.2, Paint("b"))
        beam(V3(0, 18, 0), V3(12, 31, -2), 2, 1.2, Paint("b"))
        if clumps {
            return heap([Ring(1, 46, 0, 9, 7), Ring(4, 39.5, 9.5, 8.8, 7.4, flat: 0.8), Ring(6, 31, 15, 8.8, 7.6, lift: 2, flat: 0.7)], ramp, seed, size: 4.4)
        }
        crown([((V3(0, 34, 0), V3(17, 12, 16)), ramp), ((V3(-13, 31, 3), V3(10, 8.5, 10)), ramp), ((V3(13, 33, -2), V3(11, 9, 10)), ramp),
                 ((V3(1, 45, 0), V3(11, 8, 11)), Array(ramp.dropFirst()))], seed: seed)
    }

    private mutating func birch(_ ramp: [Paint], _ seed: Int, clumps: Bool = false) {
        for (x, lean, high) in [(Float(-1.6), Float(-3), Float(31)), (2.2, 4, 26)] {
            beam(V3(x, -2, 0), V3(x + lean, high, 0), 1.5, 1, sides: 8, Paint("S"))
            for k in 0..<3 {
                let t = (Float(k) + 0.6) / 4
                block(V3(x + lean * t, high * t, 0), V3(1.5, 0.6, 1.5), Paint("k"))
            }
        }
        if clumps {
            return heap([Ring(1, 42, -0.5, 5.6, 5.6), Ring(2, 35.5, 3.6, 6.2, 5.8), Ring(3, 28, 5, 6, 5.6, lift: 2)], ramp, seed, size: 3.8)
        }
        crown([((V3(-3, 33, 0), V3(8, 10, 8)), ramp), ((V3(5, 28, 2), V3(7, 8, 7)), ramp), ((V3(0, 41, -1), V3(6, 7, 6)), Array(ramp.dropFirst()))],
              seed: seed)
    }

    private mutating func poplar(_ ramp: [Paint], _ seed: Int) {
        trunk(2.4, 14)
        heap([Ring(1, 49, 0, 4.4, 5.6), Ring(2, 41.5, 2.2, 5.2, 5.4), Ring(3, 33.5, 3.4, 5.6, 5.4), Ring(3, 25, 4, 6, 5.6), Ring(3, 17, 3.8, 5.8, 5.4)],
             ramp, seed, size: 3.8)
    }

    private mutating func sapling(_ ramp: [Paint], _ seed: Int, clumps: Bool = false) {
        trunk(1.6, 14)
        if clumps { return heap([Ring(1, 23.5, 0, 4.8, 4.4), Ring(3, 16.5, 3.6, 4.8, 4.6, lift: 1)], ramp, seed, size: 3.2) }
        crown([((V3(0, 17, 0), V3(7.5, 7, 7.5)), ramp), ((V3(1, 23, 0), V3(5, 5, 5)), Array(ramp.dropFirst()))], seed: seed, size: 3.8)
    }

    /// Dead, with forking branches and a few clinging tufts.
    private mutating func bare(_ dark: Paint, _ light: Paint, _ tuft: [Paint], _ seed: Int) {
        post(0, 0, from: -3, to: 5, 5, 3, sides: 8, dark)
        post(0, 0, from: 5, to: 18, 3, 2.2, sides: 8, dark)
        for k in 0..<4 {
            let a = Float(k) * 1.65 + Float(seed % 7), reach: Float = 9 + Float((seed >> k) % 4)
            let from = V3(0, 14 + Float(k), 0), mid = V3(sin(a) * reach, 24 + Float(k * 2), cos(a) * reach)
            beam(from, mid, 1.7, 1.1, k % 2 == 0 ? dark : light)
            let tip = mid + V3(sin(a + 0.8) * 5, 9, cos(a + 0.8) * 5), side = mid + V3(sin(a - 0.9) * 7, 4, cos(a - 0.9) * 7)
            beam(mid, tip, 1.1, 0.3, dark)
            beam(mid, side, 0.9, 0.3, light)
            if k % 2 == 0 { crown([((tip, V3(2.6, 2.4, 2.6)), tuft)], seed: seed + k, size: 2.8) }
        }
    }

    private mutating func willow(_ ramp: [Paint], _ seed: Int) {
        trunk(3.8, 28, Paint("d").mixed(Paint("n"), 0.3))
        crown([((V3(0, 36, 0), V3(16, 9, 16)), ramp), ((V3(2, 42, 0), V3(9, 6, 9)), Array(ramp.dropFirst()))], seed: seed)
        // Curtains of leaves hang almost to the ground.
        line = 0.25
        let n = 26
        for k in 0..<n {
            let a = Float(k) / Float(n) * 2 * .pi, b = a + 0.25, r: Float = 14.5, h = Float((k * 7 + seed) % 5)
            let low: Float = 13 + h * 2.2
            let p = V3(sin(a) * r, 36, cos(a) * r), q = V3(sin(b) * r, 36, cos(b) * r)
            let end = V3(sin(a + 0.12) * (r + 2.5), low, cos(a + 0.12) * (r + 2.5))
            let was = (wind, calm)
            // These swing at the lower end.
            wind = 0.02
            calm = 0
            triangle(p, end, q, ramp[k % 3])
            (wind, calm) = was
        }
        line = 1
    }

    private mutating func pine(_ seed: Int, snow: Bool, _ k: Float) {
        let was = pose
        pose = pose.scaled(k)
        post(0, 0, from: -3, to: 10, 3.2, 2.4, sides: 8, Paint("b"))
        let green = Paint.ramp("gGG")
        for t in 0..<4 {
            let low: Float = 6 + Float(t) * 9.5, r: Float = 14.5 - Float(t) * 3.1, high: Float = low + 15 - Float(t)
            let spin = Float(t) * 0.5 + Float(seed % 10)
            boughs(from: low, to: high, r, green[min(2, t)].mixed(Paint("h"), 0.12 * Float(t)), spin: spin)
            // Snow lies on the upper part of every tier.
            if snow {
                let cut: Float = t == 3 ? 0.35 : 0.55, rr: Float = r * (1 - cut) + 0.5
                post(0, 0, from: low + (high - low) * cut, to: high + 0.9, rr, 0.3, sides: 12, Paint(t == 3 ? "W" : "Z"), spin: spin)
            }
        }
        pose = was
    }

    /// A cone whose edge runs in and out, with the tips hanging a little lower.
    private mutating func boughs(from low: Float, to high: Float, _ r: Float, _ paint: Paint, spin: Float) {
        let n = 16, dark = paint * 0.9
        func edge(_ k: Int) -> V3 {
            let a = Float(k) / Float(n) * 2 * .pi + spin, out = k % 2 == 0, wide: Float = out ? r * 1.06 : r * 0.84
            return V3(sin(a) * wide, out ? low - 1 : low + 1.2, cos(a) * wide)
        }
        for k in 0..<n { triangle(edge(k), edge(k + 1), V3(0, high, 0), k % 2 == 0 ? paint : dark) }
    }

    mutating func bush(_ p: Prop) {
        let ramps: [Biome: String] = [.meadow: "Ghwl", .autumn: "raoO", .fen: "mMqQ", .snow: "GxXW"]
        let ramp = Paint.ramp(ramps[p.biome]!), v = p.look % 6, seed = p.look & 1023
        let was = pose
        pose = pose.turned(Float(p.look % 600) / 100)
        wind = 0.02
        calm = 2
        var parts: [(Ball, [Paint])] = [((V3(-1, 5, 0), V3(7, 6, 6.5)), ramp)]
        if v % 3 != 1 { parts.append(((V3(5, 3.6, 1), V3(4.8, 4.4, 4.6)), ramp)) }
        if p.biome == .meadow {
            let more = v % 3 != 1
            heap([Ring(1, 7.6, 0, 4.8, 4.2), Ring(more ? 5 : 4, 4, more ? 4.4 : 3.4, 4.2, 3.8, flat: 0.85)], ramp, seed, size: 3, at: V3(more ? 0.5 : -1, 0, 0))
        } else {
            crown(parts, seed: seed, size: 3.4)
        }
        if v == 0 || v == 4 {
            let berry = Paint(p.biome == .snow ? "R" : v == 0 ? "P" : p.biome == .fen ? "V" : "Y")
            for k in 0..<7 {
                let a = Float(k) * 2.4, up = Float(k % 4)
                blob(V3(-1 + sin(a) * 6.2, 4 + up * 1.4, cos(a) * 5.8), 1.05, [berry * 0.85, berry], lumps: 0, detail: 1)
            }
        }
        wind = 0
        pose = was
    }

    /// Cut by planes in the pixel art, and here it is simply what it is: a few flat faces.
    mutating func rock(_ p: Prop) {
        let ramps: [Biome: String] = [.meadow: "nNNsS", .autumn: "7889j", .fen: "zzDDs", .snow: "EExXZ"]
        let was = pose, seed = p.look & 1023, flat = p.look % 4 == 3
        faceted = true
        defer { faceted = false }
        pose = pose.turned(Float(p.look % 600) / 100)
        let high: Float = flat ? 4.5 : 8 + Float(p.look % 5)
        blob(V3(0, high * 0.35, 0), V3(8.6, high, 7.2), Paint.ramp(ramps[p.biome]!), seed: seed, lumps: 0.26, detail: 2)
        if p.look % 3 == 0 { blob(V3(7, 1.5, 4), V3(3.4, 3, 3), Paint.ramp(ramps[p.biome]!), seed: seed + 1, lumps: 0.3, detail: 2) }
        let cover = Paint(p.biome == .snow ? "W" : p.biome == .fen ? "q" : p.biome == .autumn ? "o" : "w")
        if p.biome == .snow || p.look % 4 == 1 {
            blob(V3(-0.5, high * 1.12, 0), V3(5.2, 1.9, 4.4), [cover * 0.9, cover], seed: seed + 2, lumps: 0.2, detail: 2)
        }
        pose = was
    }

    mutating func stump() {
        post(0, 0, from: -2, to: 2, 7, 5.4, sides: 12, Paint("b"))
        post(0, 0, from: 2, to: 7, 5.4, 5, sides: 12, Paint("b"), top: Paint("t"))
        post(0, 0, from: 7, to: 7.3, 3, 3, sides: 12, Paint("B"), top: Paint("B"))
    }

    // MARK: - Grass and flowers

    /// Six species a land in the pixel art. Here they differ in height, width and color.
    mutating func tallGrass(_ p: Prop) {
        let ramps: [Biome: String] = [.meadow: "GhwHl", .autumn: "aAeey", .fen: "mMqqQ", .snow: "xXjXZ"]
        let ramp = Paint.ramp(ramps[p.biome]!), species = p.grassLook / Scenery.grassDrawings, look = p.look
        let high: Float = [11, 14, 8.5, 12, 9.5, 16][species % 6], wide: Float = [1.3, 1, 1.8, 1.1, 1.5, 0.9][species % 6]
        material = .grass
        wind = 1 / 17
        calm = 0
        let n = 13
        for k in 0..<n {
            let h = Mesh.scatter(look, k), a = Float(h % 628) / 100, r = Float(h >> 8 & 255) / 255
            let x = sin(a) * r * 8.5, z = cos(a) * r * 8, up = high * (0.65 + Float(h >> 16 & 255) / 255 * 0.5)
            let turn = Float(h >> 4 & 255) / 40, w = wide, bend: Float = 2.6
            let side = V3(cos(turn) * w, 0, sin(turn) * w), lean = V3(sin(a) * bend, up, cos(a) * bend)
            let foot = V3(x, -1, z), tone = ramp[min(4, 1 + Int(h >> 20) % 4)]
            let mid = foot + lean * 0.55 + V3(0, up * 0.08, 0)
            quad(foot - side, foot + side, mid + side * 0.7, mid - side * 0.7, ramp[Int(h >> 22) % 2 + 1])
            triangle(mid - side * 0.7, mid + side * 0.7, foot + lean, tone)
            // Ears and seed heads.
            if species % 6 == 1 || species % 6 == 5, k % 4 == 0 { blob(foot + lean, V3(0.9, 2, 0.9), [Paint(p.biome == .meadow ? "j" : p.biome == .snow ? "T" : "t")], lumps: 0, detail: 1) }
        }
        material = .solid
        wind = 0
    }

    mutating func stubble(_ p: Prop) {
        let paint = Paint(["h", "A", "q", "x"][p.biome.rawValue])
        for k in 0..<5 {
            let h = Mesh.scatter(p.look, k), x = Float(h % 14) - 7, z = Float(h >> 8 & 15) - 7
            triangle(V3(x - 1, -0.5, z), V3(x + 1, -0.5, z), V3(x + 0.4, 2.2, z + 0.3), paint)
        }
    }

    private static let noise2 = Noise(seed: 4477)
    /// Without the top bit, because `Int` has only 32 of them in WebAssembly.
    static func scatter(_ a: Int, _ b: Int) -> Int { Int(noise2.hash(a, b) & 0x7FFF_FFFF) }

    mutating func flower(_ p: Prop) {
        if p.biome == .autumn || p.biome == .fen {
            guard p.look & 1 == 0 else { return }
            return mushrooms(Paint(p.look % 3 == 0 ? "R" : p.biome == .fen ? "v" : "t"), p.look)
        }
        guard p.biome != .snow || p.variant == 0 else { return }
        let petal = Paint(["R", "W", "V", "y"][p.look % 4])
        wind = 0.1
        material = .grass
        for k in 0..<4 {
            let h = Mesh.scatter(p.look, k), x = Float(h % 13) - 6, z = Float(h >> 8 & 15) - 7, up: Float = 3.5 + Float(h >> 12 & 3)
            triangle(V3(x - 0.5, -0.5, z), V3(x + 0.5, -0.5, z), V3(x, up, z), Paint("h"))
            post(x, z, from: up - 0.4, to: up + 1, 0.4, 1.9, sides: 8, petal, top: petal)
            block(V3(x, up + 1.1, z), V3(0.6, 0.4, 0.6), Paint("Y"))
        }
        material = .solid
        wind = 0
    }

    mutating func mushrooms(_ cap: Paint, _ look: Int) {
        for k in 0..<3 {
            let h = Mesh.scatter(look, k), big: Float = k == 0 ? 1 : 0.6
            let x = Float(h % 9) - 4 + Float(k) * 2, z = Float(h >> 8 & 7) - 3, up = 5 * big + Float(k) * 0.15
            post(x, z, from: -1, to: up, 1.2 * big, 0.9 * big, sides: 8, Paint("S"))
            post(x, z, from: up - 0.6, to: up + 2.6 * big, 3.5 * big, 1 * big, sides: 10, cap, top: cap)
            for j in 0..<3 {
                let a = Float(j) * 2.1 + Float(k)
                block(V3(x + sin(a) * 2.3 * big, up + 1.1 * big, z + cos(a) * 2.3 * big), V3(0.5, 0.5, 0.5), Paint("W"))
            }
        }
    }

    mutating func litter(_ p: Prop) {
        let was = pose
        pose = pose.turned(Float(p.look % 628) / 100)
        switch p.look % 3 {
        case 0:
            beam(V3(-6, 1.6, 0), V3(6, 1.6, 0), 2, 1.7, sides: 9, Paint(p.biome == .fen ? "G" : "b"))
            beam(V3(5.8, 1.6, 0), V3(6.3, 1.6, 0), 1.5, 1.5, sides: 9, Paint("t"))
            beam(V3(0, 2, 0), V3(1.5, 5, 1), 0.7, 0.4, Paint("b"))
        case 1:
            let ramp = [Paint.ramp("nNs"), Paint.ramp("789"), Paint.ramp("zDs"), Paint.ramp("ExX")][p.biome.rawValue]
            for k in 0..<3 {
                let a = Float(k) * 2.2
                blob(V3(sin(a) * 4, 0.7, cos(a) * 4), V3(2.6, 1.8, 2.2) * (1 - Float(k) * 0.2), ramp, seed: k + p.look % 50, lumps: 0.25, detail: 2)
            }
        default:
            let leaf = Paint(["w", "e", "q", "x"][p.biome.rawValue])
            line = 0.3
            for k in 0..<6 {
                let a = Float(k) * 1.05, c = sin(a), s = cos(a)
                let mid = V3(c * 4, 3.2, s * 4), side = V3(s * 1.4, 0, -c * 1.4)
                triangle(V3(0, 0, 0), mid - side, mid + side, leaf)
                triangle(mid - side, mid + side, V3(c * 7.5, 0.7, s * 7.5), leaf * 0.88)
            }
        }
        line = 1
        pose = was
    }

    mutating func reeds(_ p: Prop) {
        wind = 1 / 40
        line = 0.2
        for k in 0..<8 {
            let h = Mesh.scatter(p.look, k), x = Float(h % 15) - 7, z = Float(h >> 8 & 15) - 7, up: Float = 15 + Float(h >> 12 & 7)
            let foot = V3(x, -14, z), tip = V3(x + Float(h >> 16 & 3) - 1.5, up, z)
            beam(foot, tip, 0.55, 0.35, sides: 3, Paint(k % 2 == 0 ? "h" : "q"))
            if k % 3 != 1 { post(tip.x, tip.z, from: up - 4, to: up + 0.6, 1.1, 1, sides: 8, Paint("b")) }
        }
        line = 1
        wind = 0
    }

    /// Lily pads and ice, at the height of the water.
    mutating func floating(_ p: Prop) {
        let was = pose
        pose = pose.turned(Float(p.look % 628) / 100)
        if p.biome == .snow {
            post(0, 0, from: -2, to: 1.4, 6.5, 6, sides: 10, Paint("X"), top: Paint("W"))
            post(5, 5, from: -2, to: 0.9, 3, 2.6, sides: 8, Paint("X"), top: Paint("Z"))
        } else {
            for k in 0..<2 + p.look % 2 {
                let a = Float(k) * 2.3, x = sin(a) * 4, z = cos(a) * 4, r: Float = 3.6 - Float(k) * 0.7
                // A notch, as lily pads have.
                for j in 0..<7 {
                    let b = 0.35 + Float(j) * 0.8, c = b + 0.8
                    triangle(V3(x, 0.5, z), V3(x + sin(b) * r, 0.8, z + cos(b) * r), V3(x + sin(c) * r, 0.8, z + cos(c) * r), Paint(p.biome == .fen ? "q" : "h"))
                }
            }
            if p.look % 4 == 2 {
                let petal = Paint(p.biome == .fen ? "V" : "W")
                post(2, 1, from: 0.6, to: 3, 0.5, 2.2, sides: 9, petal, top: Paint("y"))
            }
        }
        pose = was
    }

    /// The plants and crystals that glow in the dark.
    mutating func glowing(_ p: Prop) {
        switch p.biome {
        case .meadow:
            for k in 0..<4 {
                let a = Float(k) * 1.7, x = sin(a) * 3.6, z = cos(a) * 3.2, up: Float = 5 + Float(k % 3) * 2
                beam(V3(0, 0, 0), V3(x, up, z), 0.5, 0.4, sides: 3, Paint("h"))
                glow = 0.9
                post(x, z, from: up, to: up + 3, 2, 0.5, sides: 9, Paint("y"), top: Paint("Y"))
                glow = 0
            }
        case .autumn:
            // Embers in a burnt stump.
            post(0, 0, from: -2, to: 5, 5.6, 4.8, sides: 10, Paint("d"), top: Paint("K"))
            glow = 1
            for k in 0..<4 {
                let a = Float(k) * 1.57
                post(sin(a) * 2, cos(a) * 2, from: 4, to: 6 + Float(k % 2) * 2, 1.4, 0.2, sides: 4, Paint(k % 2 == 0 ? "O" : "y"))
            }
            glow = 0
        case .fen:
            for (x, z, k) in [(Float(-1), Float(0), Float(1)), (4, 2, 0.6), (-4, 3, 0.5)] {
                post(x, z, from: -1, to: 7 * k, 1.3 * k, 1 * k, sides: 8, Paint("Z"))
                glow = 0.85
                post(x, z, from: 6 * k, to: 10 * k, 4.6 * k, 1.2 * k, sides: 10, Paint("C"), top: Paint("i"))
                glow = 0
            }
        case .snow:
            glow = 0.7
            for k in 0..<5 {
                let a = Float(k) * 1.26, r: Float = k == 0 ? 0 : 3.6, up: Float = k == 0 ? 12 : 6 + Float(k % 2) * 2
                let foot = V3(sin(a) * r, -1, cos(a) * r), tip = V3(sin(a) * r * 1.6, up, cos(a) * r * 1.6)
                beam(foot, foot + (tip - foot) * 0.7, 1.5, 1.5, sides: 5, Paint("C"))
                beam(foot + (tip - foot) * 0.7, tip, 1.5, 0.1, sides: 5, Paint("i"))
            }
            glow = 0
        }
    }
}
