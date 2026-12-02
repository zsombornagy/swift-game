public let tileSize = 16

struct Tile: Hashable, Sendable {
    var x: Int, y: Int
    init(_ x: Int, _ y: Int) { self.x = x; self.y = y }
    init(_ p: Vec2) {
        self.init(Int((p.x / Float(tileSize)).rounded(.down)), Int((p.y / Float(tileSize)).rounded(.down)))
    }
    var center: Vec2 { Vec2((Float(x) + 0.5) * Float(tileSize), (Float(y) + 0.5) * Float(tileSize)) }
    var neighbors: [Tile] { [Tile(x + 1, y), Tile(x - 1, y), Tile(x, y + 1), Tile(x, y - 1)] }
    func distance(to o: Tile) -> Float { center.distance(to: o.center) / Float(tileSize) }
}

enum Ground: UInt8, CaseIterable, Sendable {
    case water, sand, meadow, autumn, fen, snow, path, stone, plank
}

enum Biome: Int, CaseIterable, Sendable {
    case meadow, autumn, fen, snow
    var name: String {
        switch self {
        case .meadow: "Wickhollow"
        case .autumn: "The Cinderwood"
        case .fen: "Mirefen"
        case .snow: "Rimefell"
        }
    }
    var ground: Ground {
        switch self {
        case .meadow: .meadow
        case .autumn: .autumn
        case .fen: .fen
        case .snow: .snow
        }
    }
}

enum PropKind: Sendable {
    case tree, rock, bush, tallGrass, flower, wall, gate, torch, house, greatLantern, pedestal, sign, chest, stump
    // Decoration. The first three can be walked through or lie on water.
    case litter, reeds, floating
    case lamp, clutter, ruin, ember

    /// What feet bump into: half the width, and the rows it covers, in pixels
    /// within the tile. It follows the foot of the drawing, so nobody gets caught
    /// on thin air beside a trunk. Nil fills the whole tile.
    var footprint: (half: Float, top: Float, bottom: Float)? {
        switch self {
        case .tree: (3.5, 8, 15)
        case .lamp: (2.5, 10, 15)
        case .torch: (5, 9, 15)
        case .sign: (4, 9, 15)
        case .rock: (6.5, 6, 15)
        case .bush, .stump, .ember, .ruin: (5, 7, 15)
        case .clutter, .chest: (6, 6, 15)
        default: nil
        }
    }
}

struct Prop: Sendable {
    var kind: PropKind
    var tile: Tile
    var biome: Biome
    var variant: Int
    /// Cut grass, opened chests and lowered gates stay in the array.
    var active = true

    /// Picks between looks. Two props of one kind rarely match, and the layout
    /// of the island does not depend on how many looks there are.
    var look: Int { Int(Prop.looks.hash(tile.x, tile.y) >> 3) }
    private static let looks = Noise(seed: 1811)

    /// One kind of grass tends to grow in patches, with strays at the edges.
    var grassLook: Int {
        let n = Scenery.grassSpecies, stray = Float(look % 100) / 100 * 1.3
        let patch = Prop.looks.value(Float(tile.x) * 0.23, Float(tile.y) * 0.23) * Float(2 * n)
        return Int(patch + stray) % n * Scenery.grassDrawings + look / 128 % Scenery.grassDrawings
    }
}

struct Shrine: Sendable {
    static let radius: Float = 6.4
    /// The wall is a true circle, in pixels from the middle. Its tiles are only
    /// there for finding ways around it.
    static let wallInner: Float = 105, wallOuter: Float = 121, wallMiddle: Float = 113
    /// Half the width of the opening.
    static let gap: Float = 31

    let biome: Biome
    let center: Tile
    /// The direction of the opening.
    let gate: Vec2
    var gates: [Int] = []
    var cleared = false

    /// Whether an offset from the middle lies in the line of the opening.
    static func inGap(_ d: Vec2, gate: Vec2) -> Bool {
        d.x * gate.x + d.y * gate.y > 0 && abs(d.x * gate.y - d.y * gate.x) < gap
    }
}

struct Spawn: Sendable {
    let kind: EnemyKind
    let tile: Tile
    let biome: Biome
    var readyAt = 0
    var alive = false
}

struct World: Sendable {
    static let size = 112

    let seed: UInt64
    let village: Tile
    var ground: [Ground]
    var biome: [Biome]
    var solid: [Bool]
    /// Water blocks feet but not wings or projectiles, so it is tracked apart.
    var propAt: [Int32]
    var props: [Prop] = []
    var shrines: [Shrine] = []
    var spawns: [Spawn] = []
    var signText: [Int: String] = [:]
    var npcTiles: [Tile] = []

    @inline(__always) static func index(_ x: Int, _ y: Int) -> Int { y * size + x }
    @inline(__always) static func contains(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < size && y < size }

    init(seed: UInt64) {
        self.seed = seed
        let n = Self.size * Self.size
        village = Tile(Self.size / 2, Self.size / 2)
        ground = [Ground](repeating: .water, count: n)
        biome = [Biome](repeating: .meadow, count: n)
        solid = [Bool](repeating: false, count: n)
        propAt = [Int32](repeating: -1, count: n)
        WorldGenerator.run(&self)
    }

    func ground(_ t: Tile) -> Ground { Self.contains(t.x, t.y) ? ground[Self.index(t.x, t.y)] : .water }
    func biome(_ t: Tile) -> Biome { Self.contains(t.x, t.y) ? biome[Self.index(t.x, t.y)] : .meadow }
    func prop(_ t: Tile) -> Int? {
        guard Self.contains(t.x, t.y) else { return nil }
        let i = propAt[Self.index(t.x, t.y)]
        return i < 0 ? nil : Int(i)
    }

    func blocksSight(_ t: Tile) -> Bool {
        !Self.contains(t.x, t.y) || solid[Self.index(t.x, t.y)]
    }
    func blocksWalk(_ t: Tile) -> Bool {
        blocksSight(t) || ground[Self.index(t.x, t.y)] == .water
    }

    /// Whether this tile and the eight around it can all be walked on.
    func openAround(_ t: Tile) -> Bool {
        (-1...1).allSatisfy { dy in (-1...1).allSatisfy { !blocksWalk(Tile(t.x + $0, t.y + dy)) } }
    }

    /// Whether a box runs into the wall of a shrine, or into its closed gate.
    private func hitsShrine(_ p: Vec2, half: Vec2) -> Bool {
        for s in shrines {
            let d = p - s.center.center, far = Shrine.wallOuter + 10
            guard abs(d.x) < far, abs(d.y) < far else { continue }
            let closed = s.gates.contains { props[$0].active }
            for (sx, sy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] {
                let q = Vec2(d.x + half.x * sx, d.y + half.y * sy), r = q.length
                if r > Shrine.wallInner, r < Shrine.wallOuter, closed || !Shrine.inGap(q, gate: s.gate) { return true }
            }
        }
        return false
    }

    func blocked(_ p: Vec2, half: Vec2, flying: Bool) -> Bool {
        if hitsShrine(p, half: half) { return true }
        let a = Tile(p - half), b = Tile(p + half)
        for y in a.y...b.y {
            for x in a.x...b.x {
                let t = Tile(x, y)
                guard flying ? blocksSight(t) : blocksWalk(t) else { continue }
                // Water and the edge of the map have no prop, and block all of the tile.
                guard let id = prop(t), solid[Self.index(x, y)] else { return true }
                if props[id].kind == .wall || props[id].kind == .gate { continue }
                guard let foot = props[id].kind.footprint else { return true }
                let left = Float(x * tileSize), top = Float(y * tileSize), middle = left + Float(tileSize / 2)
                if p.x + half.x > middle - foot.half, p.x - half.x < middle + foot.half,
                   p.y + half.y > top + foot.top, p.y - half.y < top + foot.bottom { return true }
            }
        }
        return false
    }

    /// Axis-separated move with wall sliding. Returns whether anything was hit.
    @discardableResult
    func move(_ p: inout Vec2, by d: Vec2, half: Vec2, flying: Bool = false) -> Bool {
        var hit = false
        let steps = max(1, Int((max(abs(d.x), abs(d.y)) / 4).rounded(.up)))
        let s = d * (1 / Float(steps))
        for _ in 0..<steps {
            if s.x != 0 {
                let q = Vec2(p.x + s.x, p.y)
                if blocked(q, half: half, flying: flying) { hit = true } else { p = q }
            }
            if s.y != 0 {
                let q = Vec2(p.x, p.y + s.y)
                if blocked(q, half: half, flying: flying) { hit = true } else { p = q }
            }
        }
        return hit
    }

    /// Like `move`, but whoever runs into the edge of something slips around it.
    func slip(_ p: inout Vec2, by d: Vec2, half: Vec2) {
        let start = p
        move(&p, by: d, half: half)
        guard d.length > 0.1, p.distance(to: start) < d.length * 0.5 else { return }
        let sideways = abs(d.x) > abs(d.y)
        let ahead = sideways ? Vec2(d.x, 0) : Vec2(0, d.y), across = sideways ? Vec2(0, 1) : Vec2(1, 0)
        // Look for the nearest way past, starting on the side they lean toward.
        let lean: Float = (sideways ? d.y : d.x) < 0 ? -1 : 1
        var open = (true, true)
        for k in 1...Self.slipReach {
            for first in [true, false] where first ? open.0 : open.1 {
                let side = across * (first ? lean : -lean)
                let q = start + side * Float(k)
                if blocked(q, half: half, flying: false) {
                    if first { open.0 = false } else { open.1 = false }
                } else if !blocked(q + ahead, half: half, flying: false) {
                    p = start
                    move(&p, by: side * min(d.length, Float(k)), half: half)
                    return
                }
            }
        }
    }
    /// Enough to get around a trunk or a post even when meeting it head on.
    private static let slipReach = 9

    mutating func setGates(shrine: Int, closed: Bool) {
        for g in shrines[shrine].gates {
            props[g].active = closed
            let t = props[g].tile
            solid[Self.index(t.x, t.y)] = closed
        }
    }

    /// Breadth-first distances (in steps) from `start` over walkable tiles.
    func distances(from start: Tile) -> [Int32] {
        var dist = [Int32](repeating: -1, count: Self.size * Self.size)
        guard Self.contains(start.x, start.y) else { return dist }
        dist[Self.index(start.x, start.y)] = 0
        var queue = [start], head = 0
        while head < queue.count {
            let t = queue[head]
            head += 1
            let d = dist[Self.index(t.x, t.y)]
            for q in t.neighbors {
                guard Self.contains(q.x, q.y), dist[Self.index(q.x, q.y)] < 0, !blocksWalk(q) else { continue }
                dist[Self.index(q.x, q.y)] = d + 1
                queue.append(q)
            }
        }
        return dist
    }
}
