/// Grass, flowers and whatever grows in the water.
extension Scenery {
    /// What a grass looks like. Colors run from the shaded roots to the tips.
    private struct Grass {
        var ramp: String
        var height: Range<Int>
        /// How far the tips fall outward. 0 is bolt upright.
        var spread: Float = 1
        var blades = 11
        var broad = false
        var head = Head.none
        var petals = ""
        enum Head { case none, seeds, plume, flower }
    }

    /// Every land has six grasses, and each is drawn four times.
    static let grassSpecies = 6, grassDrawings = 4

    static let tallGrass: [Biome: [Sprite]] = skin("tallGrass", {
        let species: [Biome: [Grass]] = [
            .meadow: [
                Grass(ramp: "GhwHl", height: 9..<15),
                Grass(ramp: "gGhwH", height: 7..<12, spread: 1.5, blades: 9, broad: true),
                Grass(ramp: "GhwHl", height: 11..<18, spread: 0.7, blades: 9, head: .seeds, petals: "lT"),
                Grass(ramp: "Gh2Hl", height: 8..<13, spread: 1.2, head: .flower, petals: "WSy"),
                Grass(ramp: "GhwHl", height: 8..<14, head: .flower, petals: "VvY"),
                Grass(ramp: "Gh2wH", height: 5..<9, spread: 1.3),
            ],
            .autumn: [
                Grass(ramp: "b3AeT", height: 9..<15),
                Grass(ramp: "da3Ae", height: 7..<12, spread: 1.5, blades: 9, broad: true),
                Grass(ramp: "baAeT", height: 12..<18, spread: 0.6, blades: 9, head: .plume, petals: "tTJ"),
                Grass(ramp: "daoOy", height: 8..<14, spread: 1.1),
                Grass(ramp: "ba3Ae", height: 8..<13, head: .flower, petals: "RrO"),
                Grass(ramp: "b3AAe", height: 5..<9, spread: 1.3),
            ],
            .fen: [
                Grass(ramp: "mMqQQ", height: 9..<15, spread: 1.2),
                Grass(ramp: "gmGMq", height: 8..<13, spread: 1.6, blades: 9, broad: true),
                Grass(ramp: "mMqQt", height: 12..<19, spread: 0.6, blades: 8, head: .seeds, petals: "Qt"),
                Grass(ramp: "m4qQe", height: 9..<15, spread: 1.3),
                Grass(ramp: "gMqQQ", height: 8..<13, head: .flower, petals: "iCW"),
                Grass(ramp: "mM4qQ", height: 5..<9, spread: 1.4),
            ],
            .snow: [
                Grass(ramp: "NstTW", height: 8..<14, spread: 1.1, blades: 9),
                Grass(ramp: "xxXZW", height: 7..<12, spread: 1.5, blades: 9, broad: true),
                Grass(ramp: "NBtTW", height: 11..<17, spread: 0.6, blades: 7, head: .plume, petals: "TWW"),
                Grass(ramp: "cxxXW", height: 8..<13, spread: 1.2, blades: 9),
                Grass(ramp: "hhHXW", height: 6..<10, spread: 1.3, blades: 9),
                Grass(ramp: "NsXZW", height: 5..<9, spread: 1.3, blades: 8),
            ],
        ]
        var out: [Biome: [Sprite]] = [:]
        for (b, kinds) in species {
            out[b] = (0..<(grassSpecies * grassDrawings)).map { v in
                var rng = RNG(seed: UInt64(b.rawValue * 1000 + v + 80))
                return meadowPatch(kinds[v / grassDrawings], drawing: v % grassDrawings, &rng)
            }
        }
        return out
    }())

    /// What a sword leaves behind.
    static let stubble: [Biome: Sprite] = skin("stubble", {
        var out: [Biome: Sprite] = [:]
        for (b, ramp) in [(Biome.meadow, "Ghl"), (.autumn, "baT"), (.fen, "mMQ"), (.snow, "NsT")] {
            var rng = RNG(seed: 12), s = Sprite(width: 18, height: 10)
            let c = Pal.ramp(ramp)
            for _ in 0..<13 {
                let x = rng.int(1..<17), y = rng.int(3..<9)
                s[x, y] = c[0]; s[x, y - 1] = c[1]
                if rng.chance(0.4) { s[x, y - 2] = c[2] }
            }
            out[b] = s
        }
        return out
    }())

    /// Two or three clumps at different depths, so that a field has no rows.
    private static func meadowPatch(_ g: Grass, drawing: Int, _ rng: inout RNG) -> Sprite {
        var s = Sprite(width: 28, height: 28)
        let places = [[(9, 19, 0.8), (18, 22, 1.0), (11, 26, 0.9)], [(19, 18, 0.8), (9, 22, 1.0), (18, 26, 0.8)],
                      [(14, 20, 0.9), (8, 25, 0.8), (20, 25, 1.0)], [(8, 21, 1.0), (19, 24, 1.0)]][drawing] as [(Int, Int, Float)]
        for (x, y, size) in places { clump(&s, x + rng.int(0..<3) - 1, y, size, g, &rng) }
        return s
    }

    private static func clump(_ s: inout Sprite, _ cx: Int, _ base: Int, _ size: Float, _ g: Grass, _ rng: inout RNG) {
        let c = Pal.ramp(g.ramp), petals = Pal.ramp(g.petals)
        for i in 0..<g.blades {
            // Blades at the back are tall and dark, those in front short and bright.
            let front = Float(i) / Float(g.blades - 1)
            let side = rng.range(-1, 1)
            let length = Float(rng.int(g.height)) * size * (1 - abs(side) * 0.25) * (1 - front * 0.35)
            let root = Float(cx) + side * 3.6, fall = side * g.spread * length * 0.42
            let steps = max(2, Int(length))
            var tip = (x: 0, y: 0)
            for k in 0...steps {
                let t = Float(k) / Float(steps)
                let x = Int((root + fall * t * t).rounded())
                let y = base - Int((length * t * (1 - abs(side) * g.spread * 0.22 * t)).rounded())
                // Shading by height, not per blade, keeps the clump in one piece.
                let tone = Float(base - y) / (Float(g.height.upperBound) * size) * 4.4 + front * 0.7 + (side < -0.3 ? 0.5 : side > 0.4 ? -0.4 : 0)
                let color = c[clamp(Int(tone), 0, c.count - 1)]
                s[x, y] = color
                // Broad blades keep their width until near the tip and have a shaded side.
                if g.broad && t < 0.75 { s[x + 1, y] = c[clamp(Int(tone) - 1, 0, c.count - 1)] }
                tip = (x, y)
            }
            guard i % 3 == 0 else { continue }
            let (x, y) = tip
            switch g.head {
            case .none: break
            case .seeds:
                for k in 0..<4 { s[x, y - k] = petals[k / 2]; if k & 1 == 1 { s[x + (side < 0 ? -1 : 1), y - k] = petals[0] } }
            case .plume:
                for k in 0..<5 {
                    s[x, y - k] = petals[min(2, k / 2)]
                    if k > 0 && k < 4 { s[x + 1, y - k] = petals[0]; s[x - 1, y - k] = petals[1] }
                }
            case .flower:
                s[x, y - 1] = petals[0]; s[x - 1, y] = petals[0]; s[x + 1, y] = petals[1]; s[x, y + 1] = petals[1]
                s[x, y] = petals[2]
            }
        }
    }

    static let flowers: [Sprite] = skin("flowers", (0..<12).map { v in
        let c = Pal.ramp(["PRy", "WSy", "VvY", "yOr", "CcW", "WPR"][v % 6])
        var s = Sprite(width: 16, height: 10)
        for (x, y) in v < 6 ? [(3, 3), (10, 1), (7, 6)] : [(2, 1), (6, 3), (12, 2), (9, 6), (4, 6)] {
            s[x, y + 2] = Pal.index("G"); s[x, y + 3] = Pal.index("G")
            for (dx, dy) in [(-1, 0), (1, 0), (0, -1)] { s[x + dx, y + dy] = c[0] }
            s[x, y + 1] = c[1]
            s[x, y] = c[2]
        }
        return s
    })

    /// Two red ones with white spots, and a clump of brown ones.
    private static let toadstools = Sprite("""
    ....KKKKKK........
    ..KKPRRWWRKK......
    .KPRRRRWWRRRK.....
    KPWWRRRRRRWRrK....
    KRWWRRRWRRRRrK....
    KrRRRRRRRRrrrK....
    .KKKsSSSSsKKK.KKK.
    ....KWSSsKK..KPRrK
    .....KWSsK..KRWRRK
    ....KSSSSsK.KKKKKK
    .....KWSsK...KSsK.
    .....KWSsK...KSsK.
    ...h.KSSsKh.hKSsKh
    ....hhKKKh..hhKKh.
    """)
    private static let clump = Sprite("""
    ......KKKK......
    ....KKtTTtKK....
    ...KtTTtttBBK...
    ...KBtttBBBbK...
    ..KKKKSSsKKKKK..
    .KtTtKSSsKtTtBK.
    KtTttBKSsKBttBbK
    KKKKKKKSsKKKKKKK
    ..KSsKKSsKKSsK..
    ..KSsK.KsK.KSsK.
    .hKKKKhKKhhKKKKh
    """)
    static let mushrooms: [Biome: [Sprite]] = skin("mushrooms", {
        let pale = recolor(toadstools, Remap("PRWr", "TtSB")), dim = Remap("h", "M"), dry = Remap("h", "a")
        return [.meadow: [pale, clump],
                .autumn: [recolor(toadstools, dry), recolor(clump, dry)],
                .fen: [recolor(clump, Remap("hbBtT", "MpvVP")), recolor(toadstools, dim)]]
    }())

    static let reeds: [Sprite] = skin("reeds", (0..<4).map { v in
        var rng = RNG(seed: UInt64(v + 400))
        var s = Sprite(width: 16, height: 22)
        for i in 0..<7 {
            let x = 2 + i * 2 + rng.int(0..<2) - 1, h = rng.int(9..<19), c = Pal.ramp(i & 1 == 0 ? "GhH" : "mqQ")
            for k in 0..<h { s[x, 21 - k] = k < 4 ? c[0] : k < h * 2 / 3 ? c[1] : c[2] }
            if h > 13 { s.fill(x, 21 - h, 1, 1, Pal.index("t")); s.fill(x, 22 - h, 1, 4, Pal.index("b")); s.fill(x + 1, 22 - h, 1, 4, Pal.index("d")) }
        }
        return s
    })

    static let lilies: [Sprite] = skin("lilies", (0..<4).map { v in
        var s = Sprite(width: 16, height: 14)
        for (k, p) in [(5, 4, 4), (11, 9, 3), (3, 11, 2)].enumerated() where k <= v || k == 0 {
            for y in -p.2...p.2 {
                for x in -(p.2 + 1)...(p.2 + 1) {
                    let d = Float(x * x) / Float((p.2 + 1) * (p.2 + 1)) + Float(y * y * 2) / Float(p.2 * p.2)
                    // A wedge is missing from every pad.
                    guard d <= 1, !(x > 0 && abs(y) <= x / 3) else { continue }
                    s[p.0 + x, p.1 + y] = Pal.index(d > 0.68 ? "G" : y < 0 ? "H" : "h")
                }
            }
        }
        if v > 1 {
            let c = Pal.ramp(v == 2 ? "PWy" : "VWY")
            for (x, y, k) in [(4, 3, 0), (6, 3, 0), (5, 2, 1), (5, 3, 2), (5, 4, 0), (3, 2, 0), (7, 2, 0)] { s[x, y] = c[k] }
        }
        return s
    })
}
