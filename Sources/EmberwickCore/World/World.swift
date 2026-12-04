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
    /// What the source and themes call it.
    var key: String {
        switch self {
        case .meadow: "meadow"
        case .autumn: "autumn"
        case .fen: "fen"
        case .snow: "snow"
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
    // The walls of a ruin, and the stones in it that can be pushed.
    case masonry, boulder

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

/// The buildings, in the order of `Prop.variant`. One for every villager, in the order of `NPC.Role`, a barn, and a trader's
/// hut for every land. Both looks go through this, so a new one does not compile until each has a drawing of it.
enum HouseKind: Int, CaseIterable, Sendable {
    case elderHall, smithy, bakery, cottage, barn
    case meadowHut, autumnHut, fenHut, snowHut

    static func hut(of land: Biome) -> HouseKind {
        switch land {
        case .meadow: .meadowHut
        case .autumn: .autumnHut
        case .fen: .fenHut
        case .snow: .snowHut
        }
    }
}

/// What stands about in the village and beside the paths. Like `HouseKind`, every one needs a drawing in both looks.
enum ClutterKind: Int, CaseIterable, Sendable {
    case barrel, blueBarrel, crate, crates, hay, jars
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

    /// Only for a house.
    var house: HouseKind { HouseKind(rawValue: variant)! }
    /// Only for clutter.
    var clutter: ClutterKind { ClutterKind(rawValue: look % ClutterKind.allCases.count)! }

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

/// A straight bridge, which rests on land with its first and last tile.
struct Bridge: Sendable {
    /// In tiles, across.
    static let width = 2

    /// The top left tile.
    let tile: Tile
    /// In tiles. Always even, because the posts are two tiles apart.
    let length: Int
    /// East and west, or north and south.
    let eastWest: Bool
    let land: Biome

    var columns: Int { eastWest ? length : Self.width }
    var rows: Int { eastWest ? Self.width : length }
    func contains(_ t: Tile) -> Bool { t.x >= tile.x && t.y >= tile.y && t.x < tile.x + columns && t.y < tile.y + rows }
    /// The tile `along` steps from its start and `across` steps from its north or west side.
    func at(_ along: Int, _ across: Int) -> Tile { eastWest ? Tile(tile.x + along, tile.y + across) : Tile(tile.x + across, tile.y + along) }
}

struct Spawn: Sendable {
    let kind: EnemyKind
    let tile: Tile
    let biome: Biome
    var readyAt = 0
    var alive = false
}

struct World: Sendable {
    /// Tiles along each side of the map, sea included.
    static let standardSize = 512, sizes = 112...512

    let seed: UInt64
    let size: Int
    let plan: Plan
    var ground: Grid<Ground>
    var biome: Grid<Biome>
    /// The sea around the island, as opposed to ponds.
    var sea: Grid<Bool>
    var solid: Grid<Bool>
    /// Water blocks feet but not wings or projectiles, so it is tracked apart.
    var propAt: Grid<Int32>
    var props: [Prop] = []
    var shrines: [Shrine] = []
    var bridges: [Bridge] = []
    var spawns: [Spawn] = []
    var charms: [CharmSite] = []
    var signText: [Int: String] = [:]
    /// Where everyone stands: the villagers in the order of `NPC.Role`, then the traders in the order of `huts`.
    var npcTiles: [Tile] = []
    /// The top left tile of every trader's hut, one in each land.
    var huts: [Tile] = []

    var village: Tile { plan.center }

    init(seed: UInt64, size: Int = World.standardSize) {
        self = WorldGenerator.run(World(emptySeaFor: seed, size: size))
    }

    private init(emptySeaFor seed: UInt64, size: Int) {
        self.seed = seed
        // Whole chunks of ground only.
        let chunk = GroundPainter.chunk / tileSize
        self.size = (clamp(size, Self.sizes.lowerBound, Self.sizes.upperBound) + chunk - 1) / chunk * chunk
        plan = Plan(seed: seed, size: self.size)
        ground = Grid(size: self.size, repeating: .water)
        biome = Grid(size: self.size, repeating: .meadow)
        sea = Grid(size: self.size, repeating: false)
        solid = Grid(size: self.size, repeating: false)
        propAt = Grid(size: self.size, repeating: -1)
    }

    @inline(__always) func contains(_ t: Tile) -> Bool { ground.contains(t) }
    func ground(_ t: Tile) -> Ground { contains(t) ? ground[t] : .water }
    func biome(_ t: Tile) -> Biome { contains(t) ? biome[t] : .meadow }
    func prop(_ t: Tile) -> Int? {
        guard contains(t) else { return nil }
        let i = propAt[t]
        return i < 0 ? nil : Int(i)
    }

    func blocksSight(_ t: Tile) -> Bool {
        !contains(t) || solid[t]
    }
    func blocksWalk(_ t: Tile) -> Bool {
        blocksSight(t) || ground[t] == .water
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
                guard let id = prop(t), solid[t] else { return true }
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
            solid[props[g].tile] = closed
        }
    }

    /// Breadth-first distances (in steps) from `start` over walkable tiles.
    func distances(from start: Tile, within known: Grid<Bool>? = nil) -> Grid<Int32> {
        var dist = Grid<Int32>(size: size, repeating: -1)
        guard contains(start) else { return dist }
        dist[start] = 0
        var queue = [start], head = 0
        while head < queue.count {
            let t = queue[head]
            head += 1
            let d = dist[t]
            for q in t.neighbors {
                guard contains(q), dist[q] < 0, !blocksWalk(q), known?[q] ?? true else { continue }
                dist[q] = d + 1
                queue.append(q)
            }
        }
        return dist
    }
}
