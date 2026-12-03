/// Builds an island in steps: land first, then what people made, then what
/// grows, then who lives there. A path is carved to every shrine before any
/// scenery is placed, so every island can be finished by construction.
///
/// Each step has random numbers of its own. Changing one step does not shuffle
/// the others.
struct WorldGenerator {
    var world: World
    let plan: Plan
    let noise: Noise
    /// Tiles that must stay walkable and free of scenery.
    var reserved: Grid<Bool>

    static func run(_ w: World) -> World {
        var g = WorldGenerator(world: w, plan: w.plan, noise: Noise(seed: w.seed), reserved: Grid(size: w.size, repeating: false))
        g.shapeLand()
        g.clearGround()
        g.carvePaths()
        g.buildShrines()
        g.buildVillage()
        for land in Biome.allCases { g.hideHut(in: land) }
        g.growScenery()
        g.hideChests()
        g.placeMonsters()
        g.decorate()
        g.hideCharms()
        return g.world
    }

    enum Step: UInt64 { case paths = 1, shrines, village, scenery, chests, monsters, decoration, hut, secrets }
    func random(_ step: Step) -> RNG { RNG(seed: (world.seed &+ 1) &* 0x9E37_79B9_7F4A_7C15 ^ step.rawValue &* 0xD1B5_4A32) }

    // MARK: - For every step

    @discardableResult
    mutating func place(_ kind: PropKind, _ t: Tile, variant: Int = 0) -> Int {
        let id = world.props.count
        world.props.append(Prop(kind: kind, tile: t, biome: world.biome[t], variant: variant))
        world.propAt[t] = Int32(id)
        switch kind {
        case .tallGrass, .flower, .litter, .reeds, .floating: break
        default: world.solid[t] = true
        }
        return id
    }

    /// All tiles within `r` of `c`, with their distance.
    func disc(_ c: Tile, _ r: Float) -> [(tile: Tile, distance: Float)] {
        let n = Int(r.rounded(.up))
        var out: [(tile: Tile, distance: Float)] = []
        for dy in -n...n {
            for dx in -n...n {
                let d = Float(dx * dx + dy * dy).squareRoot(), t = Tile(c.x + dx, c.y + dy)
                if d <= r && world.contains(t) { out.append((t, d)) }
            }
        }
        return out
    }

    func offset(_ c: Tile, _ angle: Float, _ x: Float, _ y: Float) -> Tile {
        Tile(c.x + Int((cos(angle) * x).rounded()), c.y + Int((sin(angle) * y).rounded()))
    }

    func nearShrine(_ t: Tile, _ r: Float) -> Bool { plan.shrines.contains { $0.center.distance(to: t) <= r } }
}
