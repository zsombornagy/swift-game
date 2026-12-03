/// What grows, hides and lives between the places people built.
extension WorldGenerator {
    /// Woods, stones, bushes and grass.
    mutating func growScenery() {
        var rng = random(.scenery)
        for y in 1..<(world.size - 1) {
            for x in 1..<(world.size - 1) {
                let t = Tile(x, y), g = world.ground[t], b = world.biome[t]
                guard !reserved[t], world.propAt[t] < 0, g == b.ground || g == .sand else { continue }
                let roll = rng.unit()
                if g == .sand {
                    if roll < 0.03 { place(.rock, t) }
                    continue
                }
                let density = noise.fbm(Float(x) * 0.13 + 400, Float(y) * 0.13)
                let trees: Float = t.distance(to: plan.center) < 11 ? 0.04 : density > 0.56 ? 0.55 : density > 0.48 ? 0.2 : 0.05
                if roll < trees && ((x + y) & 1 == 0 || roll < 0.03) {
                    place(rng.chance(0.04) ? .stump : .tree, t)
                } else if rng.chance(0.025) {
                    place(.rock, t)
                } else if rng.chance(0.04) {
                    place(.bush, t)
                } else if noise.value(Float(x) * 0.22 + 900, Float(y) * 0.22) > 0.62 && rng.chance(0.75) {
                    place(.tallGrass, t)
                } else if rng.chance(b == .meadow ? 0.10 : 0.05) {
                    place(.flower, t, variant: rng.int(0..<4))
                }
            }
        }
    }

    /// Tiles out in the wild that the player can walk to.
    private func reachable() -> [Tile] {
        let steps = world.distances(from: Tile(plan.center.x, plan.center.y + 2))
        var open: [Tile] = []
        steps.forEachTile { t in
            if steps[t] > 0 && t.distance(to: plan.center) > 14 && !nearShrine(t, 11) && world.huts.allSatisfy({ $0.distance(to: t) > 13 }) { open.append(t) }
        }
        return open
    }

    mutating func hideChests() {
        var rng = random(.chests), spacing = Spacing(14, size: world.size), hidden = 0
        let open = reachable()
        for _ in 0..<(70 * plan.chests) where hidden < plan.chests && !open.isEmpty {
            let t = open[rng.int(0..<open.count)]
            // A chest in a one-tile corridor would cut the map in two.
            guard !reserved[t], world.prop(t) == nil, spacing.allows(t), world.openAround(t) else { continue }
            place(.chest, t)
            spacing.add(t)
            hidden += 1
        }
    }

    mutating func placeMonsters() {
        var rng = random(.monsters), spacing = Spacing(3.5, size: world.size)
        let open = reachable()
        for _ in 0..<(21 * plan.monsters) where world.spawns.count < plan.monsters && !open.isEmpty {
            let t = open[rng.int(0..<open.count)]
            guard spacing.allows(t) else { continue }
            // Paths are the safer way, though not a safe one.
            if rng.chance(0.9), disc(t, 10).contains(where: { world.ground[$0.tile] == .path }) { continue }
            let b = world.biome(t), r = rng.unit()
            let kind: EnemyKind = switch b {
            case .meadow: .slime
            case .autumn: r < 0.5 ? .slime : r < 0.8 ? .bat : .husk
            case .fen: r < 0.45 ? .slime : r < 0.85 ? .husk : .bat
            case .snow: r < 0.4 ? .bat : r < 0.75 ? .slime : .golem
            }
            world.spawns.append(Spawn(kind: kind, tile: t, biome: b))
            spacing.add(t)
        }
    }

    // MARK: - Decoration

    /// Lamps, ruins, clutter and small growth. Comes last, and never blocks a way.
    mutating func decorate() {
        var rng = random(.decoration), busy = Grid(size: world.size, repeating: false)
        for s in world.spawns { busy[s.tile] = true }
        lightPaths(busy)
        fillYards(&rng, busy)

        for y in 1..<(world.size - 1) {
            for x in 1..<(world.size - 1) {
                let t = Tile(x, y), g = world.ground[t], b = world.biome[t], roll = rng.unit(), pick = rng.unit()
                guard world.propAt[t] < 0 else { continue }
                let out = t.distance(to: plan.center)
                if g == .water {
                    // Nothing grows against a bridge, or it would stick out through the rails.
                    guard !world.sea[t], (-2...1).allSatisfy({ dy in (-1...1).allSatisfy { world.ground(Tile(t.x + $0, t.y + dy)) != .plank } }) else { continue }
                    let nearLand = t.neighbors.contains { world.ground($0) == b.ground }
                    if nearLand && b != .snow && roll < (b == .fen ? 0.5 : 0.28) { place(.reeds, t) }
                    else if roll < (b == .fen ? 0.34 : b == .snow ? 0.22 : 0.14) { place(.floating, t) }
                } else if g == b.ground || g == .sand {
                    if g != .sand && out > 13 && roll < 0.012 && !reserved[t] && roomy(t, busy) { place(pick < 0.5 ? .ruin : .ember, t) }
                    else if roll > 0.93 { place(.litter, t) }
                }
            }
        }
    }

    /// Blocking a tile whose eight neighbours are all open can never cut a route.
    private func roomy(_ t: Tile, _ busy: Grid<Bool>) -> Bool {
        if let id = world.prop(t), world.props[id].kind != .flower { return false }
        return !busy[t] && world.npcTiles.allSatisfy { $0.distance(to: t) > 2.2 } && !nearShrine(t, 10.5) && world.openAround(t)
    }

    /// Nor can swapping one obstacle for another.
    private func replaceable(_ t: Tile) -> Bool {
        guard let id = world.prop(t), !nearShrine(t, 9) else { return false }
        return [.tree, .rock, .bush, .stump].contains(world.props[id].kind)
    }

    /// Torches around the green, then along every path.
    private mutating func lightPaths(_ busy: Grid<Bool>) {
        var spacing = Spacing(7.5, size: world.size)
        for q in 0..<4 {
            for r in [5.5, 6.5, 4.8, 7.2] as [Float] {
                let t = offset(plan.center, Float(q) * .pi / 2 + .pi / 4, r, r)
                if roomy(t, busy) { place(.lamp, t); spacing.add(t); break }
            }
        }
        for y in 1..<(world.size - 1) {
            for x in 1..<(world.size - 1) {
                let t = Tile(x, y)
                guard world.ground[t] == world.biome[t].ground, t.neighbors.contains(where: { world.ground($0) == .path }),
                      t.distance(to: plan.center) > 9, spacing.allows(t), roomy(t, busy) || replaceable(t) else { continue }
                place(.lamp, t)
                spacing.add(t)
            }
        }
    }

    /// Barrels, crates and hay beside the houses.
    private mutating func fillYards(_ rng: inout RNG, _ busy: Grid<Bool>) {
        for h in world.props where h.kind == .house {
            for (dx, dy) in [(-1, 2), (4, 2), (5, 1), (-2, 1)] where rng.chance(0.6) {
                let t = Tile(h.tile.x + dx, h.tile.y + dy)
                if world.ground(t) == world.biome(t).ground && roomy(t, busy) { place(.clutter, t) }
            }
        }
    }
}
