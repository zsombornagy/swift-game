/// Where the charms lie. This comes after everything else and only clears away what grows there, so an island that
/// somebody is exploring already stays the way they know it.
extension WorldGenerator {
    mutating func hideCharms() {
        for charm in Charm.allCases {
            switch charm {
            case .feather: buildRuin(for: charm, in: .meadow)
            case .whirlwind: raiseCircle(for: charm, in: .fen)
            case .glassHeart: raiseCircle(for: charm, in: .snow)
            }
        }
    }

    /// The first place that fits, going from where it would be best to where there is any room at all.
    private func findRoom(for charm: Charm, in land: Biome, _ area: [(Int, Int)]) -> Tile? {
        var rng = random(.secrets)
        for _ in 0..<charm.rawValue { rng = RNG(seed: rng.next()) }
        let steps = world.distances(from: Tile(plan.center.x, plan.center.y + 2))
        var open: [Tile] = []
        steps.forEachTile { t in if steps[t] > 0 && world.ground[t] == world.biome[t].ground { open.append(t) } }
        let anywhere = open
        open.removeAll { world.biome[$0] != land }
        // On one small island in hundreds its own land has no room at all.
        for pass in 0..<5 {
            if pass == 4 { open = anywhere }
            guard !open.isEmpty else { continue }
            for _ in 0..<4000 {
                let t = open[rng.int(0..<open.count)], out = t.distance(to: plan.center)
                // The first one should be found early.
                if pass == 0 && land == .meadow && out > 36 { continue }
                guard out > (pass < 2 ? 17 : 14), !nearShrine(t, pass < 2 ? 20 : 15), world.huts.allSatisfy({ $0.distance(to: t) > (pass < 2 ? 16 : 10) }),
                      world.charms.allSatisfy({ $0.tile.distance(to: t) > 16 }) else { continue }
                let fits = area.allSatisfy { dx, dy in
                    let q = Tile(t.x + dx, t.y + dy), g = world.ground(q)
                    // Where there is no better place, it may reach into the next land, then into a pond, and in the end onto a path, which goes around it.
                    guard world.contains(q), g == land.ground || pass > 0 && g == world.biome(q).ground || pass > 1 && (g == .sand || g == .water) && !world.sea[q] || pass > 2 && g == .path else { return false }
                    return world.prop(q).map { grows(world.props[$0].kind) } ?? true
                }
                if fits { return t }
            }
        }
        return nil
    }

    private func grows(_ k: PropKind) -> Bool {
        switch k {
        case .tree, .rock, .bush, .tallGrass, .flower, .stump, .litter, .reeds, .floating, .ruin, .ember: true
        case .wall, .gate, .torch, .house, .greatLantern, .pedestal, .sign, .chest, .lamp, .clutter, .masonry, .boulder: false
        }
    }

    private mutating func clear(_ tiles: [Tile]) {
        for t in tiles {
            world.propAt[t] = -1
            world.solid[t] = false
            world.ground[t] = world.biome(t).ground
        }
        world.spawns.removeAll { s in tiles.contains(s.tile) }
    }

    /// A room without a roof. Since one can walk all around it, it never cuts a route.
    private mutating func buildRuin(for charm: Charm, in land: Biome) {
        let w = StonePuzzle.columns, h = StonePuzzle.rows
        // From the middle of the room, with a way around the walls, and two in front, where the sign stands.
        let area = (-5...(h - 1)).flatMap { dy in (-6...6).map { ($0, dy) } }
        guard let middle = findRoom(for: charm, in: land, area) else { return }
        clear(area.map { Tile(middle.x + $0.0, middle.y + $0.1) })
        var rng = random(.secrets)
        let room = StonePuzzle.rooms[rng.int(0..<StonePuzzle.rooms.count)], mirrored = rng.chance(0.5)
        let corner = Tile(middle.x - w / 2, middle.y - 3)
        var puzzle = StonePuzzle(corner: corner), chest = (id: 0, tile: corner)
        for y in -1...h {
            for x in -1...w where x == -1 || y == -1 || x == w || y == h {
                if y < h || !StonePuzzle.door.contains(x) { place(.masonry, Tile(corner.x + x, corner.y + y)) }
            }
        }
        for (y, row) in room.enumerated() {
            for (x, c) in row.utf8.enumerated() {
                let t = Tile(corner.x + (mirrored ? w - 1 - x : x), corner.y + y)
                switch c {
                case 35: place(.masonry, t)
                case 111: puzzle.stones.append(StonePuzzle.Stone(prop: place(.boulder, t), home: t))
                case 120: puzzle.plates.append(t)
                case 67: chest = (place(.chest, t, variant: charm.rawValue + 1), t)
                default: break
                }
            }
        }
        world.signText[place(.sign, Tile(corner.x + 2, corner.y + h + 1))] =
            "Every stone has its place. Push, and never pull. Walk away, and they all go home."
        world.charms.append(CharmSite(charm: charm, chest: chest.id, tile: chest.tile, puzzle: puzzle))
    }

    /// Standing stones around a chest, and nothing between them. Yet.
    private mutating func raiseCircle(for charm: Charm, in land: Biome) {
        let area = (-6...6).flatMap { dy in (-6...6).compactMap { dx in dx * dx + dy * dy <= 34 ? (dx, dy) : nil } }
        guard let t = findRoom(for: charm, in: land, area) else { return }
        clear(area.map { Tile(t.x + $0.0, t.y + $0.1) })
        let chest = place(.chest, t, variant: charm.rawValue + 1)
        for k in 0..<8 {
            let q = offset(t, Float(k) * .pi / 4 + 0.2, 4.6, 4.2)
            if world.openAround(q) { place(.ruin, q) }
        }
        world.charms.append(CharmSite(charm: charm, chest: chest, tile: t))
    }
}
