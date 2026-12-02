/// Boulders and loose stones, in the stone of each land.
extension Scenery {
    /// Fourteen arrangements, from a single boulder to a scatter of stones.
    static let rocks: [Biome: [Sprite]] = skin("rocks", {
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
    }())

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
    static func pebbles(_ biome: Biome, _ v: Int) -> Sprite {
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
}
