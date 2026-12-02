import Foundation

/// Procedurally drawn props. Shapes are lit from the top left and shaded with
/// ordered dithering over a hand-picked color ramp, dark to light.
enum Scenery {
    static let variants = 4

    static let trees: [Biome: [Sprite]] = {
        var out: [Biome: [Sprite]] = [:]
        for b in Biome.allCases {
            out[b] = (0..<variants).map { v in
                var rng = RNG(seed: UInt64(b.rawValue * 100 + v + 5))
                switch b {
                case .meadow: return broadleaf(&rng, ramp: v == 3 ? "gGhwH" : "gGhwl")
                case .autumn: return broadleaf(&rng, ramp: ["rroOy", "rRoPO", "daAey", "rroOe"][v])
                case .fen: return willow(&rng, ramp: v.isMultiple(of: 2) ? "gmMqQ" : "gmGMq")
                case .snow: return pine(&rng)
                }
            }
        }
        return out
    }()

    static let rocks: [Biome: [Sprite]] = {
        var out: [Biome: [Sprite]] = [:]
        for b in Biome.allCases {
            out[b] = (0..<3).map { v in
                var rng = RNG(seed: UInt64(v + 40))
                return rock(&rng, capped: b == .snow, mossy: b == .fen)
            }
        }
        return out
    }()

    static let bushes: [Biome: [Sprite]] = {
        let ramps: [Biome: String] = [.meadow: "gGhwl", .autumn: "rraoO", .fen: "gmMqQ", .snow: "gGxXW"]
        var out: [Biome: [Sprite]] = [:]
        for (b, ramp) in ramps {
            out[b] = (0..<3).map { v in
                var rng = RNG(seed: UInt64(v + 60))
                var s = Sprite(width: 18, height: 16)
                blobs(&s, [(6, 9, 5), (12, 9, 5), (9, 6, 5)], ramp: ramp, rng: &rng)
                if v == 0 {
                    for p in [(6, 8), (11, 6), (12, 11), (8, 11)] { s[p.0, p.1] = Pal.index(b == .snow ? "R" : "P") }
                }
                return s.outlined()
            }
        }
        return out
    }()

    static let tallGrass: [Biome: [Sprite]] = {
        let ramps: [Biome: String] = [.meadow: "GhHl", .autumn: "baAy", .fen: "mMqQ", .snow: "UxXW"]
        var out: [Biome: [Sprite]] = [:]
        for (b, ramp) in ramps {
            let r = Pal.ramp(ramp)
            out[b] = (0..<3).map { v in
                var rng = RNG(seed: UInt64(v + 80))
                var s = Sprite(width: 16, height: 14)
                for i in 0..<9 {
                    let x = 1 + i * 13 / 8 + rng.int(0..<2), h = rng.int(6..<13), lean = rng.int(0..<3) - 1
                    for k in 0..<h {
                        let c = k < 2 ? r[0] : k < h / 2 ? r[1] : k < h - 1 ? r[2] : r[3]
                        s[x + (k > h * 2 / 3 ? lean : 0), 13 - k] = c
                    }
                }
                return s
            }
        }
        return out
    }()

    static let flowers: [Sprite] = ["PRy", "WSy", "VvY", "yOr"].map { key in
        let c = Pal.ramp(key)
        var s = Sprite(width: 16, height: 10)
        for (x, y) in [(3, 3), (10, 1), (7, 6)] {
            s[x, y + 2] = Pal.index("G"); s[x, y + 3] = Pal.index("G")
            for (dx, dy) in [(-1, 0), (1, 0), (0, -1)] { s[x + dx, y + dy] = c[0] }
            s[x, y + 1] = c[1]
            s[x, y] = c[2]
        }
        return s
    }

    static let mushrooms = Sprite("""
    ................
    ...KKK..........
    ..KRWRK.........
    .KRRRWRK..KK....
    .KKSSsKK.KRWK...
    ...KSK...KRRRK..
    ...KSK....KSK...
    ....K......K....
    """)

    static let stump = Sprite("""
    ...KKKKKKKK...
    ..KTTtttTTBK..
    .KTtBBBBBtTBK.
    .KTtBTTTBtTBK.
    .KBTtBBBtTBbK.
    .KbBBTTTBBbdK.
    .KbBbBBbBbbdK.
    .KbBbBbbBbddK.
    KbbBbbBbbdbddK
    .KKKKKKKKKKKK.
    """)

    static let chest = Sprite("""
    ..KKKKKKKKKK..
    .KBttttttttbK.
    KBtBBBBBBBBbbK
    KBtBBBBBBBBbdK
    KOOOOOyyOOOOoK
    KKKKKKyYKKKKKK
    KBBBBKOOKBBbdK
    KBbbbbKKbbbbdK
    KBbbbbbbbbbbdK
    KOOOOOOOOOOOoK
    .KKKKKKKKKKKK.
    """)
    static let chestOpen = Sprite("""
    .KKKKKKKKKKKK.
    KBddddddddddbK
    KBdKKKKKKKKdbK
    KBKKKKKKKKKKbK
    KOOOOOOOOOOOoK
    KKKKKKKKKKKKKK
    KBBBBKOOKBBbdK
    KBbbbbKKbbbbdK
    KBbbbbbbbbbbdK
    KOOOOOOOOOOOoK
    .KKKKKKKKKKKK.
    """)
    static let sign = Sprite("""
    .KKKKKKKKKKKK.
    KBttttttttttbK
    KtTKKTKKKTKTBK
    KtTTTTTTTTTTBK
    KtTKKKTKTKKTBK
    KBBBBBBBBBBBbK
    .KKKKKbBKKKKK.
    .....KbBK.....
    .....KbBK.....
    .....KbBK.....
    ......KK......
    """)
    static let torch = Sprite("""
    KNSSsNnK
    .KNsNnK.
    ..KNnK..
    ..KNnK..
    ..KNnK..
    .KNsNnK.
    .KKKKKK.
    """)
    static let pedestal = Sprite("""
    .KKKKKKKKK
    KSSSSSSSSS
    KSsssssssy
    KNNNNNNNNN
    .KKNNNNNNN
    ..KNsNNNNO
    ..KNsNNNOy
    ..KNsNNNNO
    ..KNsNNNNN
    .KNssNNNNN
    KNsssssNNN
    KnnnnnnnnN
    .KKKKKKKKK
    """, mirrored: true)

    static let walls: [Sprite] = (0..<4).map { v in
        var rng = RNG(seed: UInt64(v + 20))
        var s = Sprite(width: 16, height: 28)
        let top = v == 2 ? 5 : 0
        let r = Pal.ramp("KnNsS")
        s.fill(0, top, 16, 28 - top, r[2])
        s.fill(0, top, 16, 10, r[3])
        s.fill(0, top, 16, 1, r[4])
        s.fill(0, top, 1, 10, r[4])
        for _ in 0..<7 { s[rng.int(1..<15), top + rng.int(2..<9)] = r[2] }
        s.fill(0, top + 10, 16, 1, r[0])
        for row in 0..<3 {
            let y = top + 11 + row * 6
            s.fill(0, y, 16, 1, r[3])
            s.fill(0, y + 5, 16, 1, r[0])
            s.fill(row & 1 == 0 ? 7 : 2, y, 1, 6, r[0])
            s.fill(row & 1 == 0 ? 15 : 10, y, 1, 6, r[1])
        }
        s.fill(0, 24, 16, 4, r[1])
        s.fill(0, 27, 16, 1, r[0])
        if v != 1 {
            let moss = Pal.ramp("Gh")
            for _ in 0..<14 {
                let x = rng.int(0..<16), h = rng.int(1..<5)
                for k in 0..<h { s[x, top + 8 + k] = moss[k & 1] }
            }
        }
        return s
    }

    static let gate = Sprite("""
    K.....K.
    Kv...KvK
    KVK..KVK
    KvVKKvVK
    .KvVKvK.
    .KvvVvK.
    KvVKvvVK
    KvK.KvVK
    KVKKvVvK
    KvVvVKvK
    .KvvvKK.
    KKpvvpK.
    KvpKvvpK
    KpK.KpvK
    KpKKKppK
    .KpppppK
    ..KKKKK.
    """, mirrored: true)

    static let houses: [Sprite] = (0..<5).map { house(roof: ["rRP", "uUc", "bao", "pvV", "gGh"][$0], seed: $0) }

    static let greatLantern: Sprite = {
        var s = Sprite(width: 34, height: 66)
        let stone = Pal.ramp("nNsS"), brass = Pal.ramp("boOy")
        func slab(_ y: Int, _ h: Int, _ half: Int) {
            for yy in y..<(y + h) {
                for x in (17 - half)..<(17 + half) {
                    let t = Float(x - 17 + half) / Float(2 * half)
                    s[x, yy] = t < 0.12 ? stone[3] : t < 0.4 ? stone[2] : t < 0.78 ? stone[1] : stone[0]
                }
            }
            for x in (17 - half)..<(17 + half) { s[x, y] = stone[3]; s[x, y + h - 1] = stone[0] }
        }
        slab(58, 7, 15)
        slab(52, 6, 11)
        slab(28, 24, 5)
        slab(25, 4, 9)
        // Cage
        for y in 8..<25 {
            for x in 9..<25 {
                let bar = x == 9 || x == 10 || x == 16 || x == 17 || x == 23 || x == 24
                s[x, y] = bar ? brass[x < 17 ? 2 : 1] : Pal.ink
            }
        }
        s.fill(8, 23, 18, 2, brass[1])
        s.fill(8, 7, 18, 2, brass[3])
        for k in 0..<6 { s.fill(10 + k, 6 - k, 14 - 2 * k, 1, brass[k & 1 == 0 ? 2 : 1]) }
        return s.outlined()
    }()

    // MARK: - Generators

    private static func blobs(_ s: inout Sprite, _ discs: [(Int, Int, Int)], ramp: String, rng: inout RNG) {
        let colors = Pal.ramp(ramp)
        let noise = Noise(seed: rng.next())
        for y in 0..<s.height {
            for x in 0..<s.width {
                var light: Float = -1
                for (cx, cy, r) in discs {
                    let nx = (Float(x) + 0.5 - Float(cx)) / Float(r), ny = (Float(y) + 0.5 - Float(cy)) / Float(r)
                    let d = nx * nx + ny * ny + (noise.cell(x / 2 + cx, y / 2) - 0.5) * 0.25
                    guard d < 1 else { continue }
                    let nz = max(0, 1 - nx * nx - ny * ny).squareRoot()
                    light = max(light, (-nx * 0.5 - ny * 0.65 + nz * 0.55) * 0.5 + 0.42)
                }
                guard light >= 0 else { continue }
                // Clumps of leaves, 3x2 pixels each, rather than per-pixel noise.
                let clump = noise.cell((x + (y / 2 & 1) * 2) / 3 + 50, y / 2) - 0.5
                let v = light + clump * 0.28 + (bayer(x, y) - 0.5) * 0.08
                s[x, y] = colors[clamp(Int(v * Float(colors.count)), 0, colors.count - 1)]
            }
        }
    }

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

    private static func broadleaf(_ rng: inout RNG, ramp: String) -> Sprite {
        var s = Sprite(width: 36, height: 46)
        trunk(&s, 18, 28, 44, 3, "dbB")
        let j = { (r: inout RNG) in r.int(0..<3) - 1 }
        blobs(&s, [(18, 25, 9), (9 + j(&rng), 20, 8), (26 + j(&rng), 20, 8),
                   (12 + j(&rng), 12, 8), (24 + j(&rng), 12 + j(&rng), 8), (18, 10 + j(&rng), 9)], ramp: ramp, rng: &rng)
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

    private static func pine(_ rng: inout RNG) -> Sprite {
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
                    if k < h / 2 + rng.int(0..<3) && t < 0.75 { v = t < 0.45 ? c[4] : c[3] }
                    s[x, top + k] = v
                }
            }
        }
        return s.outlined()
    }

    private static func rock(_ rng: inout RNG, capped: Bool, mossy: Bool) -> Sprite {
        var s = Sprite(width: 18, height: 17)
        let c = Pal.ramp("knNsS")
        let w = rng.range(6.5, 8), h = rng.range(5.5, 7)
        for y in 0..<17 {
            for x in 0..<18 {
                let nx = (Float(x) - 8.5) / w, ny = (Float(y) - 9) / h
                // A superellipse reads as chunky stone, not as a ball.
                let d = abs(nx * nx * nx) + abs(ny * ny * ny)
                guard d < 1 else { continue }
                let facet = nx * 0.6 + ny * 0.9 + (nx > 0.1 ? 0.35 : 0)
                var v = facet < -0.55 ? c[4] : facet < -0.05 ? c[3] : facet < 0.55 ? c[2] : facet < 1 ? c[1] : c[0]
                if capped && ny < -0.1 + nx * 0.2 { v = Pal.index(nx < 0.3 ? "W" : "X") }
                if mossy && ny < -0.3 { v = Pal.index(nx < 0 ? "q" : "M") }
                s[x, y] = v
            }
        }
        return s.outlined()
    }

    private static func house(roof: String, seed: Int) -> Sprite {
        var s = Sprite(width: 72, height: 66)
        let r = Pal.ramp(roof), wood = Pal.ramp("dbBt"), plaster = Pal.ramp("tTJS")
        // Walls
        s.fill(6, 36, 60, 28, plaster[1])
        s.fill(6, 36, 60, 4, plaster[0])
        for y in 40..<64 { for x in 6..<66 where (x * 7 + y * 13 + seed) % 41 == 0 { s[x, y] = plaster[0] } }
        for x in [6, 22, 46, 63] { s.fill(x, 36, 3, 28, wood[1]); s.fill(x, 36, 1, 28, wood[2]) }
        s.fill(6, 49, 17, 2, wood[1])
        s.fill(49, 49, 15, 2, wood[1])
        s.fill(6, 61, 60, 3, Pal.index("n"))
        for x in stride(from: 7, to: 64, by: 6) { s.fill(x, 61, 4, 2, Pal.index("N")) }
        // Door
        s.fill(29, 43, 14, 21, wood[0])
        s.fill(30, 44, 12, 20, wood[1])
        for x in [33, 37] { s.fill(x, 44, 1, 20, wood[0]) }
        s.fill(30, 44, 12, 1, wood[2])
        s.fill(39, 54, 2, 2, Pal.index("y"))
        // Windows
        for x in [11, 52] {
            s.fill(x, 41, 9, 8, wood[0])
            s.fill(x + 1, 42, 7, 6, Pal.index("y"))
            s.fill(x + 1, 42, 3, 2, Pal.index("Y"))
            s.fill(x + 4, 42, 1, 6, wood[0])
            s.fill(x + 1, 45, 7, 1, wood[0])
        }
        // Roof: overlapping shingles, darker toward the right and the eaves.
        for y in 4..<40 {
            let inset = max(0, (18 - y) / 2 + (y < 8 ? 2 : 0))
            for x in (2 + inset)..<(70 - inset) {
                let row = (y - 4) / 5, ly = (y - 4) % 5, lx = (x + row * 4) % 8
                var c = r[1]
                if ly == 4 || lx == 0 && ly > 1 { c = r[0] }
                else if ly == 0 && lx < 5 && x < 48 { c = r[2] }
                else if x > 58 - inset && (x + y) & 1 == 0 { c = r[0] }
                s[x, y] = c
            }
        }
        s.fill(10, 3, 52, 2, r[2])
        s.fill(2, 39, 68, 1, Pal.ink)
        // Chimney
        if seed != 2 {
            s.fill(52, 0, 9, 13, Pal.index("N"))
            s.fill(52, 0, 9, 2, Pal.index("s"))
            s.fill(59, 2, 2, 11, Pal.index("n"))
            for y in stride(from: 4, to: 13, by: 4) { s.fill(52, y, 9, 1, Pal.index("n")) }
        }
        return s.outlined()
    }
}
