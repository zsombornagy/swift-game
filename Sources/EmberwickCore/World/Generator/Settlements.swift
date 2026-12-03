/// What people built: the shrines and the village.
extension WorldGenerator {
    /// A ring of wall with a gate facing the village, an altar and four braziers.
    mutating func buildShrines() {
        for (k, s) in plan.shrines.enumerated() {
            let home = plan.center, toVillage = atan2(Float(home.y - s.center.y), Float(home.x - s.center.x))
            var shrine = Shrine(biome: s.biome, center: s.center, gate: Vec2(angle: toVillage))
            for (t, d) in disc(s.center, Shrine.radius + 1.5) where d >= Shrine.radius {
                let a = atan2(Float(t.y - s.center.y), Float(t.x - s.center.x))
                let gap = abs(angleDelta(a, toVillage)) * d < 1.6
                world.ground[t] = .stone
                let id = place(gap ? .gate : .wall, t)
                if gap {
                    shrine.gates.append(id)
                    world.props[id].active = false
                    world.solid[t] = false
                }
            }
            place(.pedestal, s.center, variant: k)
            for q in 0..<4 { place(.torch, offset(s.center, toVillage + .pi / 4 + Float(q) * .pi / 2, 5.5, 5.5)) }
            world.shrines.append(shrine)
        }
    }

    mutating func buildVillage() {
        var rng = random(.village)
        place(.greatLantern, plan.center)
        buildHouses(&rng)
        putUpSigns()
        settleVillagers(&rng)
        moveIn()
    }

    private mutating func buildHouses(_ rng: inout RNG) {
        let c = plan.center
        var built = 0, tries = 0
        while built < Scenery.firstHut && tries < 2000 {
            tries += 1
            // Crowded out? Look a little further from the lantern.
            let further = Float(tries / 400)
            let spot = offset(c, rng.range(0, 2 * .pi), 8.6 + further, 7.8 + further), t = Tile(spot.x - 1, spot.y)
            let footprint = (0..<2).flatMap { dy in (0..<4).map { Tile(t.x + $0, t.y + dy) } }
            // Leave room for the roof above, the doorstep below and the neighbours.
            let margin = (-3..<4).flatMap { dy in (-1..<5).map { Tile(t.x + $0, t.y + dy) } }
            guard footprint.allSatisfy({ world.ground($0) == .meadow && world.prop($0) == nil }), !margin.contains(where: isHouse) else { continue }
            let id = place(.house, t, variant: built)
            for q in footprint {
                world.solid[q] = true
                world.propAt[q] = Int32(id)
            }
            for q in margin { reserved[q] = true }
            built += 1
        }
    }

    private func isHouse(_ t: Tile) -> Bool { world.prop(t).map { world.props[$0].kind == .house } ?? false }

    /// A house up to three tiles south would hide whatever stands here.
    private func inView(_ t: Tile) -> Bool { (1...3).allSatisfy { !isHouse(Tile(t.x, t.y + $0)) } }

    /// One beside the start of every path.
    private mutating func putUpSigns() {
        let c = plan.center
        for s in plan.shrines {
            let dir = (s.center.center - c.center).normalized
            search: for out in [5, 6, 4.2, 7, 8, 9, 10] as [Float] {
                for lateral in [2.6, -2.6, 3.6, -3.6] as [Float] {
                    let t = Tile(c.center + dir * (out * 16) + dir.perpendicular * (lateral * 16))
                    guard world.prop(t) == nil, world.ground(t) == .meadow, inView(t) else { continue }
                    world.signText[place(.sign, t)] = "\(s.biome.name), \(Self.compass(dir)). Follow the path. Mind the dark."
                    break search
                }
            }
        }
    }

    /// Villagers stand on open ground near the lantern.
    private mutating func settleVillagers(_ rng: inout RNG) {
        while world.npcTiles.count < 4 {
            let a = Float(world.npcTiles.count) * .pi / 2 + rng.range(0.3, 1.2), r = rng.range(3.5, 5.5)
            let t = offset(plan.center, a, r, r)
            if world.prop(t) == nil && inView(t) && !world.npcTiles.contains(t) { world.npcTiles.append(t) }
        }
    }

    /// Houses trade places until everyone lives as near as can be to where they
    /// stand. `Scenery.houses` is in the order of the villagers, then the barn.
    private mutating func moveIn() {
        let homes = world.props.indices.filter { world.props[$0].kind == .house }
        func walk(_ house: Int, _ resident: Int) -> Float {
            guard resident < world.npcTiles.count else { return 0 }
            let t = world.props[house].tile
            return Tile(t.x + 2, t.y + 2).distance(to: world.npcTiles[resident])
        }
        for _ in homes {
            for i in homes {
                for j in homes where j < i {
                    let a = world.props[i].variant, b = world.props[j].variant
                    if walk(i, b) + walk(j, a) < walk(i, a) + walk(j, b) {
                        world.props[i].variant = b
                        world.props[j].variant = a
                    }
                }
            }
        }
    }

    /// A trader lives in every land, where no path goes. No scenery grows on one
    /// way there, so the hut can always be reached, but nothing marks it either.
    mutating func hideHut(in land: Biome) {
        var rng = random(.hut)
        for _ in 0..<land.rawValue { rng = RNG(seed: rng.next()) }
        let steps = world.distances(from: Tile(plan.center.x, plan.center.y + 2))
        var paths: [Tile] = [], open: [Tile] = []
        steps.forEachTile { t in
            let g = world.ground[t]
            if g == .path || g == .plank { paths.append(t) } else if g == land.ground && steps[t] > 0 && t.distance(to: plan.center) > 13 { open.append(t) }
        }
        // As far from the paths as there is room for.
        var away = 20 * plan.scale.squareRoot()
        for tries in 1...6000 where !open.isEmpty {
            if tries % 300 == 0 { away = max(tries < 3000 ? 7 : 5, away * 0.85) }
            let t = open[rng.int(0..<open.count)], door = Tile(t.x + 2, t.y + 2)
            let yard = (-3..<5).flatMap { dy in (-2..<6).map { Tile(t.x + $0, t.y + dy) } }
            // Small islands may only have room near the coast, a shrine or the village,
            // and as a last resort the yard spreads into the land next to it.
            let picky = tries < 3000, spreads = tries > 4500
            guard t.distance(to: plan.center) < plan.shore * (picky ? 0.7 : 1), !picky || t.distance(to: plan.center) > 16, !nearShrine(t, picky ? 18 : 14),
                  yard.allSatisfy({ world.ground($0) == (spreads ? world.biome($0) : land).ground && world.prop($0) == nil && !reserved[$0] }),
                  steps[door] > 0, paths.allSatisfy({ $0.distance(to: t) > away }) else { continue }
            for q in yard { world.ground[q] = land.ground; world.biome[q] = land }
            let id = place(.house, t, variant: HouseKind.hut(of: land).rawValue)
            for dy in 0..<2 {
                for dx in 0..<4 {
                    world.solid[Tile(t.x + dx, t.y + dy)] = true
                    world.propAt[Tile(t.x + dx, t.y + dy)] = Int32(id)
                }
            }
            for q in yard { reserved[q] = true }
            world.huts.append(t)
            world.npcTiles.append(Tile(t.x + 3, t.y + 2))
            keepWayOpen(from: door)
            return
        }
    }

    private mutating func keepWayOpen(from door: Tile) {
        let steps = world.distances(from: Tile(plan.center.x, plan.center.y + 2))
        var t = door
        while steps[t] > 0, let next = t.neighbors.first(where: { steps.contains($0) && steps[$0] == steps[t] - 1 }) {
            reserved[t] = true
            t = next
        }
    }

    static func compass(_ d: Vec2) -> String {
        let names = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
        let i = Int((d.angle / (.pi / 4)).rounded())
        return names[(i + 8) % 8]
    }
}
