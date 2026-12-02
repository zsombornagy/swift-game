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
        while built < Scenery.houses.count && tries < 2000 {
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

    static func compass(_ d: Vec2) -> String {
        let names = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
        let i = Int((d.angle / (.pi / 4)).rounded())
        return names[(i + 8) % 8]
    }
}
