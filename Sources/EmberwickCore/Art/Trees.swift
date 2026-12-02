/// Trees and bushes of every land.
extension Scenery {
    /// Several species in each land, some rarer than others.
    static let trees: [Biome: [Sprite]] = skin("trees", {
        var out: [Biome: [Sprite]] = [:]
        for b in Biome.allCases {
            out[b] = (0..<12).map { v in
                var rng = RNG(seed: UInt64(b.rawValue * 100 + v + 5))
                switch b {
                case .meadow:
                    switch v {
                    case 0...3: return broadleaf(&rng, ramp: ["gGhwl", "gGhwH", "gGh2H", "gGhwl"][v])
                    case 4, 5: return broadleaf(&rng, ramp: "gGhwl", fruit: v == 4 ? "R" : "W")
                    case 6, 7: return oak(&rng, ramp: v == 6 ? "gGhwl" : "gGh2H")
                    case 8, 9: return birch(&rng, ramp: "GhwHl")
                    case 10: return poplar(&rng, ramp: "gGhwH")
                    default: return sapling(&rng, ramp: "gGhwl")
                    }
                case .autumn:
                    switch v {
                    case 0...5: return broadleaf(&rng, ramp: ["rroOy", "rRoPO", "daAey", "rroOe", "rRRPO", "doOyY"][v])
                    case 6, 7: return oak(&rng, ramp: v == 6 ? "rroOy" : "daAey")
                    case 8, 9: return birch(&rng, ramp: v == 8 ? "oOyyY" : "aAeyY")
                    case 10: return sapling(&rng, ramp: "rroOy")
                    default: return bare(&rng, ramp: "kdb", tuft: "oO")
                    }
                case .fen:
                    switch v {
                    case 0...5: return willow(&rng, ramp: ["gmMqQ", "gmGMq", "gmMqQ", "gGMqQ", "gmGMq", "mMqQe"][v])
                    case 6, 7: return oak(&rng, ramp: "gmMqQ")
                    case 8: return sapling(&rng, ramp: "gmMqQ")
                    default: return bare(&rng, ramp: "knN", tuft: "Mq")
                    }
                case .snow:
                    switch v {
                    case 0...5: return pine(&rng, snow: 0.5, scale: 1)
                    case 6, 7: return pine(&rng, snow: 0.15, scale: 1)
                    case 8, 9: return pine(&rng, snow: 0.45, scale: 0.68)
                    case 10: return birch(&rng, ramp: "xXXZW")
                    default: return bare(&rng, ramp: "kdb", tuft: "XW")
                    }
                }
            }
        }
        return out
    }())

    static let bushes: [Biome: [Sprite]] = skin("bushes", {
        let ramps: [Biome: String] = [.meadow: "gGhwl", .autumn: "rraoO", .fen: "gmMqQ", .snow: "gGxXW"]
        var out: [Biome: [Sprite]] = [:]
        for (b, ramp) in ramps {
            out[b] = (0..<6).map { v in
                var rng = RNG(seed: UInt64(v + 60))
                var s = Sprite(width: 20, height: 18)
                let shape = [[(6, 11, 5), (12, 11, 5), (9, 8, 5)], [(10, 10, 6), (6, 12, 4)], [(5, 12, 4), (10, 10, 5), (15, 12, 4)]][v % 3]
                blobs(&s, shape, ramp: ramp, rng: &rng)
                if v == 0 || v == 4 {
                    let dots = Pal.ramp(b == .snow ? "Rr" : v == 0 ? "PR" : b == .fen ? "Vv" : "WY")
                    for p in [(6, 10), (11, 8), (12, 13), (8, 13), (5, 13), (14, 11)] where s[p.0, p.1] != 0 {
                        s[p.0, p.1] = dots[0]; s[p.0, p.1 + 1] = dots[1]
                    }
                }
                return s.outlined()
            }
        }
        return out
    }())

    private static func trunk(_ s: inout Sprite, _ cx: Int, _ top: Int, _ bottom: Int, _ half: Int, _ ramp: String) {
        let c = Pal.ramp(ramp)
        for y in top...bottom {
            let flare = y > bottom - 2 ? 1 + (y - bottom + 1) : 0
            for x in (cx - half - flare)..<(cx + half + flare) {
                let edge = x - (cx - half - flare)
                s[x, y] = edge <= 1 ? c[2] : x >= cx + half + flare - 2 ? c[0] : (x + y / 3) % 3 == 0 ? c[0] : c[1]
            }
        }
    }

    private static func oak(_ rng: inout RNG, ramp: String) -> Sprite {
        var s = Sprite(width: 48, height: 56)
        trunk(&s, 24, 34, 54, 4, "dbB")
        for k in 0..<9 { s.fill(17 + k / 2, 30 + k, 3, 1, Pal.index("b")); s.fill(28 - k / 2, 30 + k, 3, 1, Pal.index("d")) }
        let j = { (r: inout RNG) in r.int(0..<5) - 2 }
        blobs(&s, [(24, 30, 10), (12, 27 + j(&rng), 9), (36, 26 + j(&rng), 9), (9, 18, 7), (39, 17, 7),
                   (16 + j(&rng), 13, 10), (31 + j(&rng), 12, 10), (24, 10, 9)], ramp: ramp, rng: &rng)
        return s.outlined()
    }

    private static func birch(_ rng: inout RNG, ramp: String) -> Sprite {
        var s = Sprite(width: 30, height: 52)
        let j = { (r: inout RNG) in r.int(0..<3) - 1 }
        for (x, top) in [(13, 18), (17, 24)] {
            let c = Pal.ramp("NSW")
            for y in top..<51 {
                let at = x + (x == 17 ? (51 - y) / 12 : 0)
                s[at, y] = c[2]; s[at + 1, y] = c[1]; s[at + 2, y] = c[0]
                if (y * 5 + x) % 7 < 1 { s[at, y] = Pal.ink; s[at + 1, y] = Pal.index("k") }
            }
        }
        blobs(&s, [(15 + j(&rng), 27, 7), (9, 21 + j(&rng), 6), (21, 20 + j(&rng), 7), (11, 13, 7), (19, 11, 7), (15, 7, 5)], ramp: ramp, rng: &rng)
        return s.outlined()
    }

    private static func poplar(_ rng: inout RNG, ramp: String) -> Sprite {
        var s = Sprite(width: 24, height: 58)
        trunk(&s, 12, 44, 56, 2, "dbB")
        blobs(&s, [(12, 42, 7), (12, 34, 8), (12, 26, 8), (12, 18, 7), (12, 11, 5), (12, 7, 3)], ramp: ramp, rng: &rng)
        return s.outlined()
    }

    private static func sapling(_ rng: inout RNG, ramp: String) -> Sprite {
        var s = Sprite(width: 24, height: 32)
        trunk(&s, 12, 20, 30, 1, "dbB")
        blobs(&s, [(12, 16, 6), (7, 13, 5), (16, 12, 5), (12, 8, 6)], ramp: ramp, rng: &rng)
        return s.outlined()
    }

    /// A dead tree: forking branches, with a few clinging tufts.
    private static func bare(_ rng: inout RNG, ramp: String, tuft: String) -> Sprite {
        var s = Sprite(width: 40, height: 48)
        trunk(&s, 20, 24, 46, 3, ramp)
        let c = Pal.ramp(ramp), t = Pal.ramp(tuft)
        var tips: [(Float, Float)] = []
        func branch(_ x: Float, _ y: Float, _ angle: Float, _ length: Float, _ thick: Int) {
            var px = x, py = y, a = angle
            for _ in 0..<Int(length) {
                px += cos(a); py += sin(a)
                a += rng.range(-0.12, 0.12)
                s.fill(Int(px), Int(py), thick, max(1, thick - 1), c[1])
                s[Int(px), Int(py)] = c[2]
                if thick > 1 { s[Int(px) + thick - 1, Int(py)] = c[0] }
            }
            if thick > 1 {
                branch(px, py, a - rng.range(0.35, 0.7), length * 0.68, thick - 1)
                branch(px, py, a + rng.range(0.35, 0.7), length * 0.62, thick - 1)
            } else { tips.append((px, py)) }
        }
        branch(18, 27, -2.2, 12, 3)
        branch(20, 26, -0.95, 12, 3)
        branch(19, 24, -1.6, 9, 2)
        for (x, y) in tips where rng.chance(0.6) {
            s.fill(Int(x) - 1, Int(y), 3, 2, t[0]); s.fill(Int(x) - 1, Int(y) - 1, 2, 1, t[1])
        }
        return s.outlined()
    }

    private static func broadleaf(_ rng: inout RNG, ramp: String, fruit: Character? = nil) -> Sprite {
        var s = Sprite(width: 36, height: 46)
        trunk(&s, 18, 28, 44, 3, "dbB")
        let j = { (r: inout RNG) in r.int(0..<3) - 1 }
        blobs(&s, [(18, 25, 9), (9 + j(&rng), 20, 8), (26 + j(&rng), 20, 8),
                   (12 + j(&rng), 12, 8), (24 + j(&rng), 12 + j(&rng), 8), (18, 10 + j(&rng), 9)], ramp: ramp, rng: &rng)
        if let fruit {
            for (x, y) in [(9, 18), (15, 12), (25, 15), (20, 22), (12, 25), (28, 22), (21, 6), (17, 28)] {
                s[x, y] = Pal.index(fruit); s[x + 1, y] = Pal.index(fruit); s[x, y + 1] = Pal.index(fruit == "R" ? "r" : "P")
                s[x + 1, y + 1] = s[x, y + 1]
            }
        }
        return s.outlined()
    }

    private static func willow(_ rng: inout RNG, ramp: String) -> Sprite {
        var s = Sprite(width: 38, height: 46)
        trunk(&s, 19, 22, 44, 3, "kdb")
        blobs(&s, [(19, 11, 10), (10, 15, 8), (28, 15, 8)], ramp: ramp, rng: &rng)
        let c = Pal.ramp(ramp)
        var x = 2
        while x < 36 {
            let len = rng.int(8..<19), start = 13 + abs(x - 19) / 4
            for k in 0..<len {
                s[x, start + k] = c[k < len / 3 ? 3 : k < len * 2 / 3 ? 2 : 1]
                if k < len - 3 { s[x + 1, start + k] = c[1] }
            }
            x += rng.int(2..<5)
        }
        return s.outlined()
    }

    private static func pine(_ rng: inout RNG, snow: Float, scale: Float) -> Sprite {
        let full = pineShape(&rng, snow: snow)
        guard scale < 1 else { return full.outlined() }
        var s = Sprite(width: Int(Float(full.width) * scale), height: Int(Float(full.height) * scale))
        for y in 0..<s.height { for x in 0..<s.width { s[x, y] = full[Int(Float(x) / scale), Int(Float(y) / scale)] } }
        return s.outlined()
    }

    private static func pineShape(_ rng: inout RNG, snow: Float) -> Sprite {
        var s = Sprite(width: 32, height: 48)
        trunk(&s, 16, 38, 46, 2, "dbB")
        let c = Pal.ramp("gGhXW")
        for tier in (0..<4).reversed() {
            let top = 2 + tier * 9, h = 15, wide = 7 + tier * 2 + rng.int(0..<2)
            for k in 0..<h {
                let half = max(1, wide * (k + 1) / h)
                for x in (16 - half)..<(16 + half) {
                    let t = Float(x - 16 + half) / Float(2 * half)
                    let ragged = k == h - 1 && (x & 3) == 1
                    if ragged { continue }
                    var v = t < 0.35 ? c[2] : t < 0.7 ? c[1] : c[0]
                    if k > h - 4 { v = t < 0.5 ? c[1] : c[0] }
                    // Snow settles on the upper left of each tier.
                    if k < Int(Float(h) * snow) + rng.int(0..<3) && t < 0.75 { v = t < 0.45 ? c[4] : c[3] }
                    s[x, top + k] = v
                }
            }
        }
        return s
    }
}
