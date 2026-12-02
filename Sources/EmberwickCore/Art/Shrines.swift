/// The three shrines: one plan, built in the stone of each land.
struct ShrineArt {
    /// A thin strip of the wall, as tall as the wall is high. Strips are sorted
    /// with everything else, so people can stand before and behind the wall.
    struct Strip {
        let sprite: Sprite
        /// From the middle of the shrine to the sprite's left edge and to its foot.
        let x: Int, foot: Int
    }

    static let pillarRadius: Float = 9
    private static let stripRows = 2, tallest = 30

    /// From the dark seams to the brightest edges.
    private let floor: [UInt8]
    private let top: [UInt8], face: [UInt8]
    private let biome: Biome
    private let noise: Noise

    init(_ b: Biome) {
        biome = b
        noise = Noise(seed: UInt64(b.rawValue) * 97 + 5)
        let ramps: (String, String, String) = switch b {
        case .autumn: ("789jJ", "k789", "Kkk7")
        case .fen: ("mzDDs", "mzDs", "Kkmz")
        default: ("EExXZ", "UExX", "uuUE")
        }
        floor = Pal.ramp(ramps.0)
        top = Pal.ramp(ramps.1)
        face = Pal.ramp(ramps.2)
    }

    // MARK: - Floor

    /// Curved slabs in rings around the altar. `dx` and `dy` count from the middle.
    func paving(_ dx: Int, _ dy: Int) -> UInt8 {
        let x = Float(dx), y = Float(dy), r = (x * x + y * y).squareRoot()
        let a = atan2(y, x) + .pi, light = Self.lit(x, y, r)
        // The step the altar stands on.
        if r < 27 {
            if r >= 25.5 { return floor[0] }
            if r >= 23.5 { return light > 0.2 ? floor[4] : light < -0.3 ? floor[1] : floor[3] }
            if r >= 22.5 { return floor[1] }
            return floor[3]
        }
        // A smooth band that carries the runes.
        if r >= 55 && r < 72 {
            if r < 56 || r >= 71 { return floor[0] }
            if r < 57 { return light > 0.2 ? floor[1] : floor[4] }
            if r >= 70 { return light > 0.2 ? floor[4] : floor[1] }
            return noise.hash(dx >> 1, dy >> 1) % 67 == 0 ? floor[0] : floor[1]
        }
        let start: Float = r < 55 ? 27 : 72, ring = Int((r - start) / 14) + (r < 55 ? 0 : 4)
        let from: Float = start + Float(ring % 4) * 14
        let count = ((from + 7) * 2 * .pi / 21).rounded()
        let turn = a / (2 * .pi) * count + noise.cell(ring, 1), slab = turn.rounded(.down)
        let along = (turn - slab) * (2 * .pi * r / count), length = 2 * .pi * r / count
        let out = r - from
        if out < 1 || along < 1 { return cover(dx, dy, seam: true) ?? floor[0] }
        let h = noise.hash(Int(slab) % Int(count) + 40, ring)
        var tone = h % 5 == 0 ? 1 : 2
        // Edges toward the light are bright, the others dark.
        let side = (x * 0.8 - y * 0.6) / r
        if out < 2 { tone = light > 0.2 ? 1 : light < -0.2 ? 3 : tone }
        else if out >= 13 { tone = light > 0.2 ? 3 : light < -0.2 ? 1 : tone }
        else if along < 2 { tone = side > 0.2 ? 1 : side < -0.2 ? 3 : tone }
        else if along >= length - 1 { tone = side > 0.2 ? 3 : side < -0.2 ? 1 : tone }
        else if h % 6 == 1 {
            // A crack wanders across.
            let bend = (noise.value(Float(dx) * 0.22, Float(dy) * 0.22) - 0.5) * 9
            if abs(along - length / 2 + bend + out * 0.4 - 3) < 0.6 { tone = 0 }
        }
        return cover(dx, dy, seam: false) ?? floor[tone]
    }

    /// What the land has brought in: leaves, moss or snow.
    private func cover(_ dx: Int, _ dy: Int, seam: Bool) -> UInt8? {
        let x = Float(dx), y = Float(dy), h = noise.hash((dx + dy / 3) >> 2, dy >> 1)
        let patch = noise.fbm(x * 0.045 + 70, y * 0.045, octaves: 2)
        // It gathers along the wall.
        let edge = smoothstep(70, 108, (x * x + y * y).squareRoot()) * 0.16
        switch biome {
        case .fen:
            if patch + edge > (seam ? 0.52 : 0.67) { return Pal.index(h % 3 == 0 ? "Q" : "q") }
        case .snow:
            if patch + edge > 0.68 { return Pal.index("Z") }
            if patch + edge > 0.65 { return Pal.index("X") }
        default:
            let leaf = noise.hash(dx >> 1, dy &+ (dx >> 1 & 1))
            if patch + edge > 0.58 && leaf % 11 == 0 { return Pal.index(["o", "O", "R", "e"][Int(leaf >> 8) & 3]) }
        }
        return nil
    }

    /// How much a slope that faces away from the middle catches the light, -1 to 1.
    private static func lit(_ x: Float, _ y: Float, _ r: Float) -> Float { r < 0.5 ? 0 : (-x * 0.6 - y * 0.8) / r }

    // MARK: - Wall

    /// Beside the gate, then evenly around. Offsets from the middle.
    static func pillars(_ gate: Vec2) -> [Vec2] {
        let across = gate.perpendicular * (Shrine.gap + 6), ahead = gate * Shrine.wallMiddle
        return [ahead + across, ahead - across] + (1...7).map { Vec2(angle: gate.angle + Float($0) * .pi / 4, length: Shrine.wallMiddle) }
    }
    static func pillarHeight(_ k: Int) -> Int { k < 2 ? 28 : 21 }

    /// Cuts the wall into strips, back to front.
    func wall(gate: Vec2) -> [Strip] {
        let reach = Int(Shrine.wallOuter) + 6, rows = Self.stripRows
        let pillars = Self.pillars(gate)
        var out: [Strip] = []
        var y = -reach
        while y < reach {
            for half in [-reach..<0, 0..<reach] {
                var s = Sprite(width: reach, height: rows + Self.tallest)
                var from = reach, to = -1
                for row in 0..<rows {
                    for x in half {
                        let column = column(Float(x) + 0.5, Float(y + row) + 0.5, gate, pillars)
                        guard !column.isEmpty else { continue }
                        let sx = x - half.lowerBound
                        from = min(from, sx)
                        to = max(to, sx)
                        for (k, c) in column.enumerated() { s[sx, row + Self.tallest - 1 - k] = c }
                    }
                }
                guard to >= from else { continue }
                var cut = Sprite(width: to - from + 1, height: s.height)
                for yy in 0..<s.height { for xx in from...to { cut[xx - from, yy] = s[xx, yy] } }
                out.append(Strip(sprite: cut, x: half.lowerBound + from, foot: y + rows))
            }
            y += rows
        }
        return out
    }

    /// What stands on one pixel of ground, from the foot up. Nearer columns hide
    /// all but the top of those behind them, so only real faces stay visible.
    private func column(_ x: Float, _ y: Float, _ gate: Vec2, _ pillars: [Vec2]) -> [UInt8] {
        let ink = Pal.ink
        for (k, p) in pillars.enumerated() {
            let u = x - p.x, v = y - p.y, d = (u * u + v * v).squareRoot()
            guard d < Self.pillarRadius else { continue }
            let full = Self.pillarHeight(k), slim = d > 7, high = slim ? full - 4 : full
            let across = u / Self.pillarRadius
            let tone = across < -0.55 ? 3 : across < 0.05 ? 2 : across < 0.6 ? 1 : 0
            return (0..<high).map { z in
                if z == high - 1 {
                    if d > 8 && v < 0 { return ink }
                    if slim { return top[across < 0 ? 2 : 1] }
                    if biome == .snow { return Pal.index(d > 6 && across > 0.2 ? "X" : "Z") }
                    return d > 6 ? top[across - v / 9 < 0 ? 3 : 1] : top[2]
                }
                // Drums of stone, with a plinth and a capital.
                if z == 0 || abs(u) > 8 { return ink }
                if z >= high - 4 || z < 4 { return top[max(0, tone - (z == 1 ? 1 : 0))] }
                return z % 7 == 4 ? face[0] : tone == 3 ? top[1] : face[tone + 1]
            }
        }
        let r = (x * x + y * y).squareRoot()
        guard r >= Shrine.wallInner, r < Shrine.wallOuter, !Shrine.inGap(Vec2(x, y), gate: gate) else { return [] }
        let a = atan2(y, x) + .pi
        // Blocks along the top. Some have crumbled.
        let count = (2 * Float.pi * Shrine.wallMiddle / 15).rounded(), turn = a / (2 * .pi) * count
        let block = Int(turn), h = noise.hash(block, 9), along = (turn - Float(block)) * 15
        let high = h % 6 == 0 ? 10 : h % 6 == 1 ? 13 : 16
        let outward = y > 0  // the face we see looks away from the middle
        let nx = outward ? x / r : -x / r
        let tone = nx < -0.45 ? 3 : nx < 0.35 ? 2 : 1
        return (0..<high).map { z in
            if z == high - 1 {
                // The far edge is an outline, the near one a bright lip.
                let far = outward ? r - Shrine.wallInner : Shrine.wallOuter - r
                let near = outward ? Shrine.wallOuter - r : r - Shrine.wallInner
                if far < 1 { return ink }
                if let c = crown(x, y, near) { return c }
                if along < 1 { return top[0] }
                if near < 1.5 || far < 2 { return top[3] }
                return top[noise.hash(Int(x) >> 1, Int(y) >> 1) % 13 == 0 ? 1 : h % 4 == 0 ? 1 : 2]
            }
            if z == 0 { return ink }
            let course = z / 5, brick = a * r / 10 + (course & 1 == 0 ? 0 : 0.5)
            if z % 5 == 0 || (brick - brick.rounded(.down)) * 10 < 1 { return face[0] }
            if let c = hanging(a * r, high - 1 - z) { return c }
            if z % 5 == 4 { return tone == 3 ? top[1] : face[min(3, tone + 1)] }
            return face[noise.hash(Int(brick), course) % 5 == 0 ? max(1, tone - 1) : tone]
        }
    }

    /// Snow, moss or leaves on top of the wall.
    private func crown(_ x: Float, _ y: Float, _ near: Float) -> UInt8? {
        let n = noise.fbm(x * 0.06 + 11, y * 0.06 + 7, octaves: 2), h = noise.hash(Int(x + y / 3 + 300) >> 2, Int(y + 300) >> 1)
        switch biome {
        case .snow: return n > 0.36 ? Pal.index(near < 1.5 ? "W" : h % 9 == 0 ? "X" : "Z") : nil
        case .fen: return n > 0.5 ? Pal.index(h % 4 == 0 ? "Q" : h % 4 == 1 ? "M" : "q") : nil
        default: return n > 0.6 ? Pal.index(["o", "a", "O", "o"][Int(h & 3)]) : nil
        }
    }

    /// Vines, creepers or icicles, `down` pixels below the top.
    private func hanging(_ along: Float, _ down: Int) -> UInt8? {
        let strand = Int(along) / 2, h = noise.hash(strand, 77)
        guard noise.value(along * 0.035, 3) > 0.48, down < Int(h % 10) else { return nil }
        switch biome {
        case .snow: return down < Int(h % 5) && Int(along) & 1 == 0 ? Pal.index(down == 0 ? "Z" : "i") : nil
        case .fen: return Pal.index((down + strand) % 3 == 0 ? "Q" : "M")
        default: return Pal.index((down + strand) % 3 == 0 ? "o" : (down + strand) % 3 == 1 ? "r" : "a")
        }
    }

    // MARK: - Furniture

    /// A bowl on a carved block, for the ember to float over.
    static let altars: [Biome: Sprite] = skin("altars", {
        let art = Sprite("""
        ...KKKKKKKKKK
        .KKSSSSSSSSSS
        KSSsssnnnnnnn
        KSssnnkkkkkkk
        KsssnnnnVVVVV
        KNssssssnnnnn
        KNNssssssssss
        .KKNNNNNNNNNN
        ...KKnnnnnnnn
        ....KSsNNNNNN
        ....KsNNNNNNV
        ....KsNNVNNVV
        ....KsNNVNVVN
        ....KsNNVNNVV
        ....KsNNNNNNV
        ....KsNNNNNNN
        ...KSSsssssss
        ..KSSssssssss
        ..KsNNNNNNNNN
        ..KnnnnnnnnnN
        ...KKKKKKKKKK
        """, mirrored: true)
        func dress(_ stone: String, _ inlay: String) -> Sprite { Scenery.recolor(art, Remap("SsNnV", stone + inlay)) }
        return [.autumn: dress("J987", "O"), .fen: dress("sDzm", "l"), .snow: dress("ZXxE", "C")]
    }())

    static let brazier: Sprite = skin("brazier", Sprite("""
    KKKKKKKK
    KOyYyOOo
    KNssNNNn
    .KNsNNnn
    ..KNNnnK
    ...KKKNn
    ...KnKNn
    ..KnK.KN
    ..KnK.KN
    .KnK..KN
    .KK...KK
    """, mirrored: true))

    /// Eight signs, carved into the floor. They light up as the shrine is cleansed.
    static let runes: [[String]] = [
        ["..#..", ".#.#.", "#.#.#", "..#..", "..#.."], ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
        ["###..", "#.#..", "#####", "..#.#", "..###"], ["..#..", "..#..", "#.#.#", ".###.", "..#.."],
        ["#.#.#", "#.#.#", "#.#.#", ".###.", "..#.."], ["####.", "...#.", ".###.", ".#...", ".####"],
        [".###.", "#...#", "#.#.#", "#...#", ".###."], ["#..#.", "#.#..", "##.##", "#.#..", "#..#."],
    ]
}
