/// Gentle hills, for the eye only: the game itself is played on a plane. Everything is lifted by the height of the ground
/// beneath it. Shores, bridges, shrines and houses stay level.
struct Relief {
    /// How many tiles each tile is from the nearest level one, and from the nearest land.
    private var inland: Grid<UInt8>
    private(set) var offshore: Grid<UInt8>
    private let noise: Noise
    private static let far: UInt8 = 9
    static let highest: Float = 26

    init(_ world: World) {
        noise = Noise(seed: world.seed ^ 0x4111)
        var level = Grid<UInt8>(size: world.size, repeating: Self.far), land = level
        func water(_ t: Tile) -> Bool { world.ground[t] == .water || world.ground[t] == .plank }
        for y in 0..<world.size {
            for x in 0..<world.size {
                let t = Tile(x, y)
                if water(t) { level[t] = 0 } else { land[t] = 0 }
            }
        }
        func flatten(_ from: Tile, _ w: Int, _ h: Int) {
            for y in from.y..<(from.y + h) { for x in from.x..<(from.x + w) where level.contains(Tile(x, y)) { level[Tile(x, y)] = 0 } }
        }
        for p in world.props where p.kind == .house { flatten(Tile(p.tile.x - 1, p.tile.y - 1), 6, 4) }
        for s in world.shrines { flatten(Tile(s.center.x - 9, s.center.y - 9), 19, 19) }
        for b in world.bridges { flatten(Tile(b.tile.x - 1, b.tile.y - 1), b.columns + 2, b.rows + 2) }
        for s in world.charms { if let p = s.puzzle { flatten(Tile(p.corner.x - 2, p.corner.y - 2), StonePuzzle.columns + 4, StonePuzzle.rows + 5) } }
        flatten(Tile(world.village.x - 3, world.village.y - 3), 7, 7)
        inland = Self.spread(level)
        offshore = Self.spread(land)
    }

    /// Two sweeps across the map give every tile its distance.
    private static func spread(_ from: Grid<UInt8>) -> Grid<UInt8> {
        var g = from
        let n = g.size
        for y in 0..<n {
            for x in 0..<n {
                var d = g[Tile(x, y)]
                if x > 0 { d = min(d, g[Tile(x - 1, y)] + 1) }
                if y > 0 { d = min(d, g[Tile(x, y - 1)] + 1) }
                g[Tile(x, y)] = d
            }
        }
        for y in (0..<n).reversed() {
            for x in (0..<n).reversed() {
                var d = g[Tile(x, y)]
                if x < n - 1 { d = min(d, g[Tile(x + 1, y)] + 1) }
                if y < n - 1 { d = min(d, g[Tile(x, y + 1)] + 1) }
                g[Tile(x, y)] = d
            }
        }
        return g
    }

    /// Blended between the middles of the tiles.
    private func sample(_ g: Grid<UInt8>, _ x: Float, _ z: Float) -> Float {
        let limit = Float(g.size) - 1.001
        let fx = clamp(x / 16 - 0.5, 0, limit), fy = clamp(z / 16 - 0.5, 0, limit)
        let ix = Int(fx), iy = Int(fy), tx = fx - Float(ix), ty = fy - Float(iy)
        let a = lerp(Float(g[Tile(ix, iy)]), Float(g[Tile(ix + 1, iy)]), tx)
        let b = lerp(Float(g[Tile(ix, iy + 1)]), Float(g[Tile(ix + 1, iy + 1)]), tx)
        return lerp(a, b, ty)
    }

    /// The height of the ground at a place in the game.
    func height(_ x: Float, _ z: Float) -> Float {
        let free = smoothstep(0.9, 8, sample(inland, x, z))
        return free > 0 ? free * Self.highest * smoothstep(0.22, 0.85, noise.fbm(x * 0.0075, z * 0.0075, octaves: 2)) : 0
    }
    func height(_ p: Vec2) -> Float { height(p.x, p.y) }

    /// How far out on the water, in tiles.
    func depth(_ x: Float, _ z: Float) -> Float { sample(offshore, x, z) }
}

/// The ground and the water of one square of the map.
struct GroundBuilder {
    /// In tiles, along each side.
    static let chunk = 16
    /// Triangles along each side of a tile.
    private static let parts = 3, step = Float(tileSize) / Float(parts)
    static let waterLevel: Float = -6.5

    let world: World
    let relief: Relief
    let painter: GroundPainter
    private let noise = Noise(seed: 60606)
    private static let tones: [(Paint, Paint, Paint)] = ([
        // Darker, as it is, and lighter, in the order of `Ground`.
        ("j", "j", "J"), ("j", "J", "J"), ("h", "2", "w"), ("a", "3", "A"), ("M", "4", "q"), ("X", "5", "Z"), ("a", "6", "6"), ("N", "N", "s"), ("6", "6", "6"),
    ] as [(Character, Character, Character)]).enumerated().map { k, t in
        // Dry, greenish grass under orange trees, or they would not stand out from it.
        func paint(_ key: Character) -> Paint { k == Int(Ground.autumn.rawValue) ? Paint(key).mixed(Paint("Q"), 0.55) : Paint(key) }
        return (paint(t.0), paint(t.1), paint(t.2))
    }
    private struct Corner { var at: V3, normal: V3, kind: Ground, wet: Bool, edge: Float = 1 }
    /// How far from the next kind of ground a corner can tell, in game pixels.
    static let reach: Float = 6
    private static let beds = ["jtn", "jtn", "QMm", "Xxu"].map { Paint.ramp($0) }

    private func wet(_ t: Tile) -> Bool {
        let g = world.ground(t)
        guard g == .plank, let b = world.bridges.first(where: { $0.contains(t) }) else { return g == .water }
        // A bridge rests on land with both ends.
        let along = b.eastWest ? t.x - b.tile.x : t.y - b.tile.y
        return along > 0 && along < b.length - 1
    }

    /// The corner `i`, `j` thirds of a tile from the corner of the map. It only lies under water if everything around it does, so
    /// the ground ends exactly where the game says it does.
    private func corner(_ i: Int, _ j: Int) -> Corner {
        let x = Float(i) * Self.step, z = Float(j) * Self.step
        let x0 = Self.tile(i - 1), x1 = Self.tile(i), y0 = Self.tile(j - 1), y1 = Self.tile(j)
        let wet = wet(Tile(x0, y0)) && wet(Tile(x1, y0)) && wet(Tile(x0, y1)) && wet(Tile(x1, y1))
        // Off the grid, or every edge would run along it.
        let jx = x + (noise.cell(i, j) - 0.5) * 3.8, jz = z + (noise.cell(i + 7000, j) - 0.5) * 3.8
        if wet { return Corner(at: V3(jx, -11 - 5 * min(4, relief.depth(x, z)) - noise.cell(i, j + 9000) * 2, jz), normal: V3(0, 1, 0), kind: .water, wet: true) }
        let h = relief.height(jx, jz), reach: Float = 5
        let normal = h > 0 ? V3(h - relief.height(jx + reach, jz), reach, h - relief.height(jx, jz + reach)).unit : V3(0, 1, 0)
        return Corner(at: V3(jx, h, jz), normal: normal, kind: kind(jx, jz), wet: false)
    }

    /// Rounded down, also beyond the western and northern edge of the map.
    private static func tile(_ corner: Int) -> Int { (corner + parts * 1024) / parts - 1024 }

    func build(_ cx: Int, _ cy: Int, ground: inout Mesh, water: inout Mesh) {
        let n = Self.chunk * Self.parts, i0 = cx * n, j0 = cy * n
        var corners: [Corner] = []
        // One more on every side, so that both squares agree on their common corners.
        let m = n + 3
        corners.reserveCapacity(m * m)
        for j in -1...n + 1 { for i in -1...n + 1 { corners.append(corner(i0 + i, j0 + j)) } }
        for j in 1...n + 1 { for i in 1...n + 1 { corners[j * m + i].edge = edge(corners, j * m + i, m) } }
        ground.grain = 0
        for j in 0..<n {
            for i in 0..<n {
                let k = (j + 1) * m + i + 1, a = corners[k], b = corners[k + 1], d = corners[k + m], c = corners[k + m + 1]
                if noise.hash(i0 + i, j0 + j) & 1 == 0 {
                    face(a, d, c, &ground)
                    face(a, c, b, &ground)
                } else {
                    face(a, d, b, &ground)
                    face(b, d, c, &ground)
                }
                if a.wet || b.wet || c.wet || d.wet { surface(i0 + i, j0 + j, &water) } else {
                    tuft(i0 + i, j0 + j, a, mixed: b.kind != a.kind || c.kind != a.kind || d.kind != a.kind, &ground)
                }
            }
        }
    }

    /// How far it is from a corner to the next kind of ground, as a part of `reach`.
    private func edge(_ all: [Corner], _ k: Int, _ m: Int) -> Float {
        let c = all[k]
        guard !c.wet else { return 1 }
        var near = Self.reach
        for o in [-m - 1, -m, -m + 1, -1, 1, m - 1, m, m + 1] where !all[k + o].wet && all[k + o].kind != c.kind {
            let p = border(c, all[k + o]).at - c.at
            near = min(near, (p.x * p.x + p.z * p.z).squareRoot())
        }
        return near / Self.reach
    }

    /// Short grass, in the color of the ground it grows out of. It stands in loose patches and closely along the paths, whose edges
    /// would otherwise look cut out.
    private func tuft(_ i: Int, _ j: Int, _ near: Corner, mixed: Bool, _ ground: inout Mesh) {
        let patch = noise.value(Float(i) * 0.11 + 300, Float(j) * 0.11)
        for k in 0..<(mixed ? 3 : 1) {
            let h = Mesh.scatter(i * 3 + k, j + 20_000)
            guard mixed || Float(h >> 20 & 255) / 255 < smoothstep(0.45, 0.8, patch) * 0.55 else { continue }
            let x = (Float(i) + Float(h & 255) / 255) * Self.step, z = (Float(j) + Float(h >> 8 & 255) / 255) * Self.step, k = kind(x, z)
            guard k == .meadow || k == .autumn || k == .fen || k == .snow else { continue }
            let y = relief.height(x, z), paint = tone(k, V3(x, y, z)), tip = paint.mixed(Self.tones[Int(k.rawValue)].2, 0.6) * 1.08
            for b in 0..<3 {
                let a = Float(h >> 4 & 63) / 10 + Float(b) * 2.1, high = 2.6 + Float(h >> (10 + b) & 7) * 0.32
                let foot = V3(x + sin(a) * 1.1, y - 0.4, z + cos(a) * 1.1), side = V3(0.62, 0, 0.25 * cos(a))
                ground.material = .grass
                ground.wind = 0
                ground.soft((foot - side, near.normal, paint), (foot + side, near.normal, paint), (foot + V3(sin(a) * 1.5, high, cos(a) * 1.5), near.normal, tip))
                ground.material = .solid
            }
        }
    }

    private func kind(_ x: Float, _ z: Float) -> Ground {
        let k = painter.kind(world, Int(x.rounded(.down)), Int(z.rounded(.down)))
        guard k == .water else { return k }
        // The land goes on to the edge, and only a beach has sand there.
        let t = Tile(Int(x.rounded(.down)) >> 4, Int(z.rounded(.down)) >> 4)
        for dy in -1...1 { for dx in -1...1 where world.ground(Tile(t.x + dx, t.y + dy)) == .sand { return .sand } }
        return world.biome(t).ground
    }

    /// Where one kind of ground ends between two corners. The same from both sides, or there would be cracks.
    private func border(_ a: Corner, _ b: Corner) -> Corner {
        let (from, to) = a.kind.rawValue < b.kind.rawValue ? (a, b) : (b, a)
        var low: Float = 0, high: Float = 1
        for _ in 0..<4 {
            let t = (low + high) / 2, p = from.at + (to.at - from.at) * t
            if kind(p.x, p.z) == from.kind { low = t } else { high = t }
        }
        // Not right at a corner, or slivers would be left.
        let t = clamp((low + high) / 2, 0.08, 0.92)
        return Corner(at: from.at + (to.at - from.at) * t, normal: from.normal + (to.normal - from.normal) * t, kind: from.kind, wet: false, edge: 0)
    }

    /// Cut along the borders between kinds of ground, so that the edge of a path is a line and not a row of triangles.
    private func face(_ a: Corner, _ b: Corner, _ c: Corner, _ ground: inout Mesh) {
        if a.wet || b.wet || c.wet { return bank(a, b, c, &ground) }
        func put(_ p: Corner, _ q: Corner, _ r: Corner, _ k: Ground) {
            ground.land([p, q, r].map { (($0.at, $0.normal, tone(k, $0.at)), $0.edge) }, k)
        }
        /// `p` is of another kind than both others.
        func cut(_ p: Corner, _ q: Corner, _ r: Corner) {
            let pq = border(p, q), pr = border(p, r)
            put(p, pq, pr, p.kind)
            put(pq, q, r, q.kind)
            put(pq, r, pr, q.kind)
        }
        if a.kind == b.kind && b.kind == c.kind { return put(a, b, c, a.kind) }
        if b.kind == c.kind { return cut(a, b, c) }
        if a.kind == c.kind { return cut(b, c, a) }
        if a.kind == b.kind { return cut(c, a, b) }
        let ab = border(a, b), bc = border(b, c), ca = border(c, a)
        let m = Corner(at: (ab.at + bc.at + ca.at) * (1 / 3), normal: ab.normal + bc.normal + ca.normal, kind: a.kind, wet: false, edge: 0)
        for (p, next, last) in [(a, ab, ca), (b, bc, ab), (c, ca, bc)] {
            put(p, next, m, p.kind)
            put(p, m, last, p.kind)
        }
    }

    /// What leads down into the water, and the bed of it: dark earth below the turf, and smooth like the rest of the ground.
    private func bank(_ a: Corner, _ b: Corner, _ c: Corner, _ ground: inout Mesh) {
        func put(_ p: Corner) -> Mesh.Soft {
            let x = Int(p.at.x.rounded(.down)), z = Int(p.at.z.rounded(.down))
            let t = Tile(x >> 4, z >> 4), land = world.biome(t), bed = Self.beds[land.rawValue]
            guard p.wet else { return (p.at, V3(0, 1, 0), Self.banks[Int(p.kind.rawValue)]) }
            let deep = clamp((-13 - p.at.y) / 14, 0, 1)
            let below = deep < 0.5 ? bed[0].mixed(bed[1], deep * 2) : bed[1].mixed(bed[2], deep * 2 - 1)
            // Right below the edge it is half earth.
            return (p.at, V3(0, 1, 0), below.mixed(Self.banks[Int(land.ground.rawValue)], world.contains(t) && world.sea[t] ? 0 : 0.6 * (1 - deep)))
        }
        ground.soft(put(a), put(b), put(c))
    }
    /// The earth of every kind of ground where it breaks off, in the order of `Ground`.
    private static let banks: [Paint] = Ground.allCases.map { k in
        switch k {
        case .water, .sand: Paint("j").mixed(Paint("t"), 0.25)
        case .meadow, .path, .plank: Paint("t").mixed(Paint("b"), 0.4)
        case .autumn: Paint("b")
        case .fen: Paint("M").mixed(Paint("b"), 0.4)
        case .snow: Paint("X")
        case .stone: Paint("N")
        }
    }

    /// Large, soft patches a little lighter or darker. Detail is left to what stands on the ground.
    private func tone(_ k: Ground, _ p: V3) -> Paint {
        let t = Self.tones[Int(k.rawValue)]
        let patch = noise.value(p.x * 0.016, p.z * 0.016) * 0.7 + noise.value(p.x * 0.045 + 50, p.z * 0.045) * 0.3
        let dark = 1 - smoothstep(0.22, 0.48, patch), light = smoothstep(0.52, 0.78, patch)
        return t.1.mixed(t.0, dark * 0.5).mixed(t.2, light * 0.5)
    }

    /// Shallow water is clear and pale, and deep water is dark.
    private func surface(_ i: Int, _ j: Int, _ water: inout Mesh) {
        water.material = .water
        let tile = Tile(Self.tile(i), Self.tile(j)), land = world.biome(tile)
        let sea = world.contains(tile) ? world.sea[tile] : true
        func put(_ di: Int, _ dj: Int) {
            let x = Float(i + di) * Self.step, z = Float(j + dj) * Self.step
            let d = relief.depth(x, z), t = smoothstep(0.4, 5, d)
            // Triangles with corners all over the place glint better than a grid does.
            let jx = (noise.cell(i + di + 500, j + dj) - 0.5) * 3, jz = (noise.cell(i + di, j + dj + 500) - 0.5) * 3
            water.corner(V3(x + jx, Self.waterLevel, z + jz), Self.waters.color(land, sea: sea, deep: t), alpha: lerp(0.62, 0.96, t), last: 1 - smoothstep(0.45, 2.4, d))
        }
        if (i + j) & 1 == 0 {
            put(0, 0); put(0, 1); put(1, 1)
            put(0, 0); put(1, 1); put(1, 0)
        } else {
            put(0, 0); put(0, 1); put(1, 0)
            put(1, 0); put(0, 1); put(1, 1)
        }
    }
    /// From the shore outward.
    struct Waters {
        private let clear: [Paint], murky: [Paint], icy: [Paint]

        init(_ theme: Theme) {
            let stops = Water.stops(theme)
            // More of a teal than in the pixel art, whose blue turns gray in this light.
            clear = stops.clear.enumerated().map { k, c in
                // What a theme chose stays as it is.
                theme.water[Water.colors[k].name] == nil ? Paint(c).mixed(Paint(30, 150, 160), 0.42) : Paint(c)
            }
            murky = stops.murky.map { Paint($0) }
            icy = stops.icy.map { Paint($0) }
        }

        func color(_ land: Biome, sea: Bool, deep t: Float) -> Paint {
            let c: [Paint] = switch land {
            case .fen where !sea: murky
            case .snow where !sea: icy
            case .meadow, .autumn, .fen, .snow: clear
            }
            return t < 0.5 ? c[0].mixed(c[1], t * 2) : c[1].mixed(c[2], t * 2 - 1)
        }
    }
    private static let waters = Waters(Theme.current)
}
