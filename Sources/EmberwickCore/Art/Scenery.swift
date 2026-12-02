/// Procedurally drawn props. Shapes are lit from the top left and shaded
/// with a hand-picked color ramp, dark to light.
enum Scenery {
    /// Several species in each land, some rarer than others.
    static let trees: [Biome: [Sprite]] = {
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
    }()

    /// Fourteen arrangements, from a single boulder to a scatter of stones.
    static let rocks: [Biome: [Sprite]] = {
        // Center, base, half width and half height of each stone, back to front.
        let layouts: [[(x: Int, base: Int, w: Float, h: Float)]] = [
            [(15, 27, 11, 9.5)], [(15, 27, 10, 8)], [(14, 27, 9, 10)],
            [(15, 27, 12, 6)], [(15, 27, 7.5, 12.5)], [(15, 27, 8, 7)],
            [(12, 25, 8.5, 9), (21, 27, 5.5, 5)], [(18, 25, 8.5, 8), (9, 27, 6, 6)],
            [(11, 24, 6, 10.5), (19, 27, 7.5, 7.5)], [(15, 23, 9, 8), (8, 27, 5, 4.5), (21, 27, 6, 5)],
            [(15, 26, 11, 6), (14, 17, 7.5, 5)], [(9, 25, 5.5, 5), (20, 26, 6.5, 6), (13, 28, 4, 3.5)],
            [(9, 27, 6, 9), (20, 27, 6.5, 8)], [(15, 27, 11.5, 10.5)],
        ]
        var out: [Biome: [Sprite]] = [:]
        for b in Biome.allCases {
            out[b] = layouts.indices.map { v in
                var rng = RNG(seed: UInt64(b.rawValue * 100 + v + 40))
                var s = Sprite(width: 30, height: 30)
                for part in layouts[v] {
                    let stone = boulder(part.w, part.h, b, mossy: b == .fen ? rng.chance(0.6) : v % 4 == 1, &rng)
                    stack(stone, onto: &s, x: part.x, base: part.base)
                }
                bedIn(&s, b, &rng)
                return s
            }
        }
        return out
    }()

    /// A block cut by random planes. Every cut is one flat face, shaded by how
    /// squarely it meets the light, which is what makes it look hewn.
    private static func boulder(_ w: Float, _ h: Float, _ biome: Biome, mossy: Bool, _ rng: inout RNG) -> Sprite {
        struct Face { var x: Float, y: Float, z: Float, d: Float, tone: Float }
        var faces: [Face] = []
        func cut(_ x: Float, _ y: Float, _ z: Float, _ d: Float) {
            let l = (x * x + y * y + z * z).squareRoot()
            let nx = x / l, ny = y / l, nz = z / l
            faces.append(Face(x: nx, y: ny, z: nz, d: d, tone: (-nx * 0.52 - ny * 0.66 + nz * 0.54 + 0.16) * 3.8))
        }
        // The outline: an uneven polygon.
        let turn = rng.range(0, 1)
        for k in 0..<7 {
            let a = (Float(k) + turn + rng.range(-0.25, 0.25)) / 7 * 2 * .pi
            cut(cos(a), sin(a), 0.28, rng.range(0.84, 0.98))
        }
        // The faces we look at.
        let wide: [(Float, Float, Float, Float)] = [(0, -0.95, 0.55, 0.66), (-0.75, -0.25, 0.65, 0.74), (0.75, -0.1, 0.6, 0.72),
                                                    (-0.2, 0.35, 0.9, 0.72), (0.35, 0.55, 0.75, 0.78), (0.35, -0.65, 0.65, 0.78)]
        for f in wide { cut(f.0 + rng.range(-0.25, 0.25), f.1 + rng.range(-0.22, 0.22), f.2, f.3 + rng.range(-0.06, 0.08)) }

        var s = Sprite(width: Int(w * 2) + 4, height: Int(h * 2) + 4)
        let cx = Float(s.width - 1) / 2, cy = Float(s.height - 1) / 2
        func face(_ x: Int, _ y: Int) -> Int? {
            let px = (Float(x) - cx) / w, py = (Float(y) - cy) / h
            guard py < 0.86 else { return nil }
            var best = 0, depth = Float.infinity
            for (i, f) in faces.enumerated() {
                let z = (f.d - f.x * px - f.y * py) / f.z
                if z < depth { depth = z; best = i }
            }
            return depth > 0 ? best : nil
        }
        let noise = Noise(seed: rng.next())
        let stone = Pal.ramp([.meadow: "knNsS", .autumn: "k789J", .fen: "kzDsS", .snow: "kExXZ"][biome]!)
        let cover = Pal.ramp([.meadow: "GhH", .autumn: "MqQ", .fen: "GMq", .snow: "xZW"][biome]!)
        for x in 0..<s.width {
            var fromTop = 0
            for y in 0..<s.height {
                guard let f = face(x, y) else { continue }
                fromTop += 1
                var tone = faces[f].tone
                // Worn edges catch the light where a bright face turns into a darker one.
                for (dx, dy) in [(1, 0), (0, 1)] {
                    if let g = face(x + dx, y + dy), g != f, faces[g].tone < faces[f].tone - 0.35 { tone += 0.9; break }
                }
                if face(x, y + 2) == nil { tone -= 0.8 }
                let grain = noise.cell(x, y)
                if grain < 0.05 { tone -= 1 } else if grain > 0.97 { tone += 0.8 }
                var c = stone[clamp(Int(tone), 0, 4)]
                // Snow and moss lie on whatever faces up, and creep over the edge.
                let ragged = noise.value(Float(x) * 0.45, 3) * 5
                let up = -faces[f].y
                if biome == .snow ? (up > 0.5 && Float(fromTop) < h * 1.1 || Float(fromTop) < 1 + ragged)
                    : mossy && noise.value(Float(x) * 0.19 + 9, Float(y) * 0.24) * 0.7 + up * 0.42 - Float(fromTop) / (h * 4) > 0.44 {
                    c = cover[tone > 2.6 ? 2 : tone > 1.3 ? 1 : 0]
                } else if biome != .snow && noise.cell(x / 2 + 70, y / 2) > 0.978 {
                    // Lichen.
                    c = Pal.index(biome == .autumn ? "e" : biome == .fen ? "Q" : "s")
                }
                s[x, y] = c
            }
        }
        // Larger stones have split a little with age.
        if w > 7.5 && rng.chance(0.65) {
            var x = Int(cx + rng.range(-0.35, 0.45) * w)
            let y0 = Int(cy - h * rng.range(0.1, 0.7)), y1 = min(s.height - 3, y0 + Int(h * rng.range(0.6, 1.1)))
            for y in max(1, y0)..<max(max(1, y0), y1) {
                if s[x, y] != 0 && s[x - 1, y] != 0 && s[x + 1, y] != 0 {
                    s[x, y] = stone[0]
                    if y & 1 == 0 { s[x + 1, y] = stone[3] }
                }
                if rng.chance(0.5) { x += rng.chance(0.6) ? 1 : -1 }
            }
        }
        return s.outlined()
    }

    /// Loose stones, too small to be in the way.
    private static func pebbles(_ biome: Biome, _ v: Int) -> Sprite {
        var rng = RNG(seed: UInt64(biome.rawValue * 10 + v + 700))
        var s = Sprite(width: 18, height: 12)
        let places: [(Int, Int, Float, Float)] = v == 0 ? [(11, 7, 3.6, 2.8), (5, 10, 2.6, 2.1), (14, 11, 1.8, 1.6)]
            : [(5, 7, 2.2, 1.9), (12, 9, 4, 2.4), (6, 11, 1.7, 1.5)]
        for (x, base, w, h) in places { stack(boulder(w, h, biome, mossy: false, &rng), onto: &s, x: x, base: base) }
        return s
    }

    private static func stack(_ top: Sprite, onto s: inout Sprite, x cx: Int, base: Int) {
        let left = cx - top.width / 2, upper = base + 2 - top.height
        for y in 0..<top.height { for x in 0..<top.width where top[x, y] != 0 { s[left + x, upper + y] = top[x, y] } }
    }

    /// Grass or drifted snow around the foot, so that stones sit in the ground.
    private static func bedIn(_ s: inout Sprite, _ biome: Biome, _ rng: inout RNG) {
        let c = Pal.ramp([.meadow: "GhH", .autumn: "baA", .fen: "mMq", .snow: "XZW"][biome]!)
        let tufts = Noise(seed: rng.next())
        for x in 0..<s.width {
            guard let foot = (0..<s.height).last(where: { s[x, $0] != 0 }), foot > 20 else { continue }
            if biome == .snow {
                let h = 1 + Int(2.4 * abs(sin(Float(x) * 0.42)))
                for k in 0..<h { s[x, foot - k] = k == h - 1 ? c[2] : c[1] }
            } else if tufts.cell(x / 5, 0) < 0.6 {
                // Tufts five blades wide, tallest in the middle.
                let h = 4 - abs(x % 5 - 2) + rng.int(0..<2)
                for k in 0..<h { s[x, foot - k] = c[k == 0 ? 0 : k < h - 1 ? 1 : 2] }
            }
        }
    }

    static let bushes: [Biome: [Sprite]] = {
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
    }()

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
    static let tallGrass: [Biome: [Sprite]] = {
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
    }()

    /// What a sword leaves behind.
    static let stubble: [Biome: Sprite] = {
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
    }()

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

    static let flowers: [Sprite] = (0..<12).map { v in
        let c = Pal.ramp(["PRy", "WSy", "VvY", "yOr", "CcW", "WPR"][v % 6])
        var s = Sprite(width: 16, height: 10)
        for (x, y) in v < 6 ? [(3, 3), (10, 1), (7, 6)] : [(2, 1), (6, 3), (12, 2), (9, 6), (4, 6)] {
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

    // MARK: - Decoration

    static let lamp: Sprite = {
        var s = Sprite(width: 10, height: 27)
        let wood = Pal.ramp("dbB"), iron = Pal.ramp("knNs")
        s.fill(4, 8, 2, 18, wood[1])
        s.fill(4, 8, 1, 18, wood[2])
        s.fill(3, 24, 4, 2, wood[0])
        // An iron basket holds the fire.
        s.fill(2, 4, 6, 1, iron[2])
        s.fill(3, 5, 4, 3, iron[1])
        s.fill(3, 5, 1, 3, iron[3])
        s.fill(2, 2, 1, 2, iron[2]); s.fill(7, 2, 1, 2, iron[1])
        s.fill(4, 13, 2, 1, iron[2])
        return s.outlined()
    }()

    static let clutter: [Sprite] = [
        barrel(lid: "BtT"), barrel(lid: "uUc"), crates(high: false), crates(high: true), hay(), jars(),
    ]

    static let ruins: [Sprite] = (0..<6).map { v in
        var rng = RNG(seed: UInt64(v + 300))
        let r = Pal.ramp("knNsS")
        var s = Sprite(width: 18, height: 32)
        if v < 3 {
            // A broken column.
            let top = [4, 12, 18][v]
            for x in 4..<14 {
                let jag = top + (x * 7 + v * 5) % 4
                for y in jag..<28 { s[x, y] = x < 6 ? r[4] : x < 9 ? r[3] : x < 12 ? r[2] : r[1] }
                s[x, jag] = r[4]
                if x % 3 == 0 { for y in (jag + 2)..<27 { s[x, y] = r[x < 9 ? 2 : 1] } }
            }
            s.fill(2, 27, 14, 4, r[2]); s.fill(2, 27, 14, 1, r[4]); s.fill(12, 28, 4, 3, r[1])
        } else {
            // A leaning marker stone, round, square or pointed.
            for y in 12..<31 {
                let up = 30 - y, lean = v == 4 ? up / 7 : 0
                let half = v == 3 ? (up > 14 ? 18 - up + 1 : 5) : v == 4 ? (up > 16 ? 4 : 5) : max(1, 7 - up / 3)
                for x in (9 - half + lean)..<(9 + half + lean) {
                    let t = x - (9 - half + lean)
                    s[x, y] = t < 1 ? r[4] : t < half ? r[3] : t < half * 2 - 2 ? r[2] : r[1]
                }
            }
            for (x, y) in [(8, 18), (9, 18), (8, 20), (9, 20), (10, 20), (8, 22), (9, 22)] where s[x, y] != 0 { s[x, y] = r[1] }
        }
        let moss = Pal.ramp("Gh")
        for _ in 0..<16 {
            let x = rng.int(3..<15), y = rng.int(17..<31)
            if s[x, y] != 0 { s[x, y] = moss[rng.int(0..<2)]; if s[x + 1, y] != 0 { s[x + 1, y] = moss[0] } }
        }
        return s.outlined()
    }

    /// Things that glow in the dark: lantern flowers, smouldering stumps, fungi and crystals.
    static let embers: [Biome: Sprite] = {
        var out: [Biome: Sprite] = [:]
        out[.meadow] = shining(Sprite("""
        ....KK......
        ...KyyK..KK.
        ..KyYYyKKyyK
        ..KOyyOKyYyK
        ...KOOKKOyOK
        ....KhK.KOK.
        .KK..hK.KhK.
        KyyK.KhKhK..
        KOyOK.KhK...
        .KOK.KKhKK..
        ..KhKhhhhhK.
        ...KGhGGhGK.
        ....KKKKKK..
        """), "yYO")
        out[.autumn] = shining(Sprite("""
        ..K......K....
        .KdK.K..KdK...
        .KdkKdKKkdK...
        .KdkdddkddKK..
        .KkdoddkdokdK.
        .KddOokdoOddK.
        .KkdyOodOyokK.
        .KdoYyOdyYOdK.
        .KdoyYOoYyOdK.
        KddkoOokoOkddK
        KkddkdddkddkdK
        .KKKKKKKKKKKK.
        """), "oOyY")
        out[.fen] = shining(Sprite("""
        ......KKKK....
        ....KKCCCCKK..
        ...KCiiCCiCCK.
        ..KCiWiCCiiCcK
        ..KccCCCCCCccK
        .KKKKKsSsKKKK.
        KCiiCKKSsK....
        KcCCcKKSsK.KK.
        .KKSKK.SsKKCiK
        ..KSK.KSsKKccK
        ..KSsKKSsK.KSK
        ...KKsSSsKKSK.
        ....KKKKKKKK..
        """), "CicW")
        out[.snow] = shining(Sprite("""
        ......KK......
        .....KiWK.....
        .....KiCK..KK.
        ....KiWCcKKiWK
        ....KiWCcKKiCK
        .KK.KiCCcKiWcK
        KiWKKiWCcKiCcK
        KiCKKiCCcKiCUK
        KiCcKiWCUKCcUK
        KCCcKiCCUKCcUK
        .KCcUCCcUUcUK.
        .KXXWWXXWWXXK.
        ..KKKKKKKKKK..
        """), "iCW")
        return out
    }()

    static let litter: [Biome: [Sprite]] = {
        let log = Sprite("""
        ..KKKKKKKKKKKK..
        .KTtKBBtBBBBBbK.
        KTBTtKBBbBBbBbdK
        KtTBtKbbbbbbbddK
        .KttKbddbdddddK.
        ..KKKKKKKKKKKK..
        """)
        let fern = Sprite("""
        ...h....h...
        .h..h..h..h.
        hHh.hHHh.hHh
        .hHhHhhHhHh.
        ...hHhhHh...
        .hhHhGGhHhh.
        hHh..GG..hHh
        """)
        let shrooms = mushrooms
        let pale = Remap("RWSs", "tTSs"), dry = Remap("hHG", "AeB"), dull = Remap("hHG", "qQm"), frosted = Remap("BtTbd", "BtWbd")
        return [.meadow: [fern, log, pebbles(.meadow, 0), fern, recolor(shrooms, pale), pebbles(.meadow, 1)],
                .autumn: [recolor(fern, dry), log, shrooms, pebbles(.autumn, 0), recolor(shrooms, pale), pebbles(.autumn, 1)],
                .fen: [recolor(fern, dull), recolor(log, Remap("BtTbd", "MqQmm")), shrooms, pebbles(.fen, 0), pebbles(.fen, 1)],
                .snow: [recolor(log, frosted), pebbles(.snow, 0), pebbles(.snow, 1)]]
    }()

    static let reeds: [Sprite] = (0..<4).map { v in
        var rng = RNG(seed: UInt64(v + 400))
        var s = Sprite(width: 16, height: 22)
        for i in 0..<7 {
            let x = 2 + i * 2 + rng.int(0..<2) - 1, h = rng.int(9..<19), c = Pal.ramp(i & 1 == 0 ? "GhH" : "mqQ")
            for k in 0..<h { s[x, 21 - k] = k < 4 ? c[0] : k < h * 2 / 3 ? c[1] : c[2] }
            if h > 13 { s.fill(x, 21 - h, 1, 1, Pal.index("t")); s.fill(x, 22 - h, 1, 4, Pal.index("b")); s.fill(x + 1, 22 - h, 1, 4, Pal.index("d")) }
        }
        return s
    }

    static let lilies: [Sprite] = (0..<4).map { v in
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
    }

    static let floes: [Sprite] = (0..<3).map { (v: Int) -> Sprite in
        var s = Sprite(width: 18, height: 12)
        let noise = Noise(seed: UInt64(v + 77))
        for y in 0..<10 {
            for x in 0..<18 {
                let nx = (Float(x) - 8.5) / (8.5 - Float(v) * 1.5), ny = (Float(y) - 4.5) / (4.8 - Float(v) * 0.6)
                let chipped: Float = (noise.cell(x / 3, y / 2) - 0.5) * 0.5
                guard abs(nx) + abs(ny) * 0.8 + chipped < 1 else { continue }
                s[x, y] = Pal.index(ny < -0.2 ? "W" : "Z")
                for k in 1...2 where s[x, y + k] == 0 { s[x, y + k] = Pal.index(k == 1 ? "x" : "c") }
            }
        }
        return s
    }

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
                let v = light + clump * 0.28
                s[x, y] = colors[clamp(Int(v * Float(colors.count)), 0, colors.count - 1)]
            }
        }
    }

    /// Marks colors that shine by themselves.
    private static func shining(_ s: Sprite, _ colors: String) -> Sprite {
        let set = Pal.ramp(colors)
        return Sprite(width: s.width, height: s.height, pixels: s.pixels.map { set.contains($0) ? $0 | Pal.glowBit : $0 })
    }

    private static func recolor(_ s: Sprite, _ r: Remap) -> Sprite {
        Sprite(width: s.width, height: s.height, pixels: s.pixels.map { r.map[Int($0)] })
    }

    private static func barrel(lid: String) -> Sprite {
        var s = Sprite(width: 14, height: 18)
        let w = Pal.ramp("dbBt"), l = Pal.ramp(lid)
        for y in 3..<17 {
            let half = y < 5 || y > 14 ? 5 : 6
            for x in (7 - half)..<(7 + half) {
                let t = x - (7 - half)
                s[x, y] = y == 6 || y == 13 ? Pal.index(t < 3 ? "s" : "n") : t < 2 ? w[3] : t < 5 ? w[2] : t < 9 ? w[1] : w[0]
            }
        }
        s.fill(3, 1, 8, 4, l[1]); s.fill(2, 2, 10, 2, l[1]); s.fill(3, 1, 6, 1, l[2]); s.fill(3, 4, 8, 1, l[0])
        return s.outlined()
    }

    private static func crates(high: Bool) -> Sprite {
        var s = Sprite(width: 18, height: 28)
        let w = Pal.ramp("dbBtT")
        func crate(_ x: Int, _ y: Int, _ n: Int) {
            s.fill(x, y, n, 3, w[4]); s.fill(x, y + 3, n, n - 2, w[2])
            s.fill(x, y + 3, n, 1, w[3]); s.fill(x, y + n, n, 1, w[1])
            s.fill(x, y + 3, 1, n - 2, w[3]); s.fill(x + n - 1, y + 3, 1, n - 2, w[0])
            for k in 1..<(n - 3) { s[x + k + 1, y + 3 + k] = w[1] }
        }
        crate(3, 14, 12)
        if high { crate(5, 5, 9) }
        return s.outlined()
    }

    private static func hay() -> Sprite {
        var s = Sprite(width: 20, height: 18)
        var rng = RNG(seed: 91)
        blobs(&s, [(6, 11, 5), (14, 11, 5), (10, 8, 6)], ramp: "BteyY", rng: &rng)
        for _ in 0..<26 {
            let x = rng.int(2..<18), y = rng.int(3..<16)
            if s[x, y] != 0 && s[x + 1, y + 1] != 0 { s[x, y] = Pal.index("B"); s[x + 1, y + 1] = Pal.index("t") }
        }
        return s.outlined()
    }

    private static func jars() -> Sprite {
        var s = Sprite(width: 18, height: 15)
        for (cx, base, r, ramp) in [(5, 12, 4, "boP"), (12, 13, 4, "UcC")] {
            let c = Pal.ramp(ramp)
            for y in -r...r { for x in -r...r where x * x + y * y <= r * r { s[cx + x, base - r + y] = x < -1 ? c[2] : x < 2 ? c[1] : c[0] } }
            s.fill(cx - 2, base - 2 * r - 1, 4, 2, c[1]); s.fill(cx - 1, base - 2 * r - 1, 2, 1, Pal.ink)
        }
        return s.outlined()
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
        // Flower boxes, climbing ivy, a round attic window: no two homes alike.
        if seed % 2 == 0 {
            for x in [10, 51] {
                s.fill(x, 50, 11, 3, wood[0]); s.fill(x, 50, 11, 1, wood[2])
                for k in 0..<5 { s[x + 1 + k * 2, 49] = Pal.index("h"); s[x + 1 + k * 2, 48] = Pal.index(["P", "y", "W"][(k + seed / 2) % 3]) }
            }
        }
        if seed == 1 || seed == 4 {
            let noise = Noise(seed: UInt64(seed))
            for y in 40..<63 {
                for x in 6..<26 where noise.cell(x / 2, y / 2) > 0.30 + Float(x - 6) * 0.045 + Float(62 - y) * 0.006 {
                    s[x, y] = Pal.index(noise.cell(x, y + 99) > 0.6 ? "w" : noise.cell(x, y) > 0.4 ? "h" : "G")
                }
            }
        }
        // Roof: overlapping shingles, darker toward the right and the eaves.
        for y in 4..<40 {
            let inset = max(0, (18 - y) / 2 + (y < 8 ? 2 : 0))
            for x in (2 + inset)..<(70 - inset) {
                let row = (y - 4) / 5, ly = (y - 4) % 5, lx = (x + row * 4) % 8
                var c = r[1]
                if ly == 4 || lx == 0 && ly > 1 { c = r[0] }
                else if ly == 0 && lx < 5 && x < 48 { c = r[2] }
                else if x > 64 - inset { c = r[0] }
                s[x, y] = c
            }
        }
        s.fill(10, 3, 52, 2, r[2])
        s.fill(2, 39, 68, 1, Pal.ink)
        if seed == 0 || seed == 3 {
            for y in -5...5 { for x in -5...5 where x * x + y * y < 30 { s[26 + x, 24 + y] = x * x + y * y > 15 ? wood[1] : Pal.index(x == 0 || y == 0 ? "d" : "y") } }
        }
        // Chimney
        if seed != 2 {
            s.fill(52, 0, 9, 13, Pal.index("N"))
            s.fill(52, 0, 9, 2, Pal.index("s"))
            s.fill(59, 2, 2, 11, Pal.index("n"))
            for y in stride(from: 4, to: 13, by: 4) { s.fill(52, y, 9, 1, Pal.index("n")) }
        }
        // Every window has a light in it. The doorknob does not.
        let knob = (39..<41, 54..<56)
        for y in 0..<s.height {
            for x in 0..<s.width where !(knob.0.contains(x) && knob.1.contains(y)) && y < 48 {
                if s[x, y] == Pal.index("y") || s[x, y] == Pal.index("Y") { s[x, y] |= Pal.glowBit }
            }
        }
        return s.outlined()
    }
}
