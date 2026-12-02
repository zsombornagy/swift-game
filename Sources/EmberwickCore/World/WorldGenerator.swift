/// Builds the island: one village, three biomes, three shrines, and a carved
/// path to each shrine so every seed is completable by construction.
enum WorldGenerator {
    private static let size = World.size

    static func run(_ w: inout World) {
        var rng = RNG(seed: w.seed &* 0x2545_F491 &+ 77)
        let noise = Noise(seed: w.seed)
        let c = w.village
        let rotation = rng.range(0, 2 * .pi)
        let shrineBiomes: [Biome] = [.autumn, .fen, .snow]
        let angles = (0..<3).map { rotation + Float($0) * 2 * .pi / 3 + rng.range(-0.2, 0.2) }
        let centers = angles.map { a in
            Tile(c.x + Int((cos(a) * 36).rounded()), c.y + Int((sin(a) * 36).rounded()))
        }

        // Tiles that must stay walkable and free of scenery.
        var reserved = [Bool](repeating: false, count: size * size)

        // 1. Island silhouette and biomes.
        for y in 0..<size {
            for x in 0..<size {
                let i = World.index(x, y)
                let fx = Float(x), fy = Float(y)
                let dx = fx - Float(c.x), dy = fy - Float(c.y)
                let wobble = noise.fbm(fx * 0.06, fy * 0.06) - 0.5
                let r = (dx * dx + dy * dy).squareRoot()
                // The second term keeps a ring of sea inside the map's edge.
                let d = max(r + wobble * 22, r - 2)

                let a = atan2(dy, dx) + (noise.fbm(fx * 0.08 + 50, fy * 0.08) - 0.5) * 1.1
                let nearest = (0..<3).min { abs(angleDelta(a, angles[$0])) < abs(angleDelta(a, angles[$1])) }!
                let biome: Biome = d < 19 ? .meadow : shrineBiomes[nearest]
                w.biome[i] = biome

                if d > 51 {
                    w.ground[i] = .water
                } else if d > 48 {
                    w.ground[i] = biome == .snow ? .snow : .sand
                } else {
                    let pond = noise.fbm(fx * 0.11 + 200, fy * 0.11 + 90)
                    let threshold: Float = biome == .fen ? 0.60 : 0.71
                    w.ground[i] = pond > threshold ? .water : biome.ground
                }
            }
        }

        // 2. Village green.
        forDisc(c, 10.5) { t, d in
            let i = World.index(t.x, t.y)
            w.ground[i] = d < 3.4 ? .path : .meadow
            w.biome[i] = .meadow
            if d < 7 { reserved[i] = true }
        }

        // 3. Shrine floors.
        for (k, sc) in centers.enumerated() {
            forDisc(sc, 10) { t, d in
                let i = World.index(t.x, t.y)
                w.biome[i] = shrineBiomes[k]
                w.ground[i] = d < Shrine.radius + 1 ? .stone : shrineBiomes[k].ground
                if d < 9 { reserved[i] = true }
            }
        }

        // 4. Winding paths, village to shrine, bridging any water.
        for sc in centers {
            let from = Vec2(Float(c.x) + 0.5, Float(c.y) + 0.5), to = Vec2(Float(sc.x) + 0.5, Float(sc.y) + 0.5)
            let side = (to - from).normalized.perpendicular
            let phase = rng.range(0, 100)
            for s in 0...200 {
                let t = Float(s) / 200
                let sway = (noise.value(phase + t * 4, 3.7) - 0.5) * 18 * sin(min(1, t * 1.25) * .pi)
                let p = from + (to - from) * t + side * sway
                let mid = Tile(Int(p.x.rounded(.down)), Int(p.y.rounded(.down)))
                forDisc(mid, 1.3) { q, _ in
                    let i = World.index(q.x, q.y)
                    reserved[i] = true
                    if w.ground[i] == .stone { return }
                    w.ground[i] = w.ground[i] == .water || w.ground[i] == .plank ? .plank : .path
                }
            }
        }

        // 5. Shrine walls, with a gated gap facing the village.
        for (k, sc) in centers.enumerated() {
            let toVillage = atan2(Float(c.y - sc.y), Float(c.x - sc.x))
            var shrine = Shrine(biome: shrineBiomes[k], center: sc, gate: Vec2(angle: toVillage))
            forDisc(sc, Shrine.radius + 1.5) { t, d in
                guard d >= Shrine.radius else { return }
                let a = atan2(Float(t.y - sc.y), Float(t.x - sc.x))
                let gap = abs(angleDelta(a, toVillage)) * d < 1.6
                w.ground[World.index(t.x, t.y)] = .stone
                let id = place(&w, gap ? .gate : .wall, t, variant: rng.int(0..<4))
                if gap {
                    shrine.gates.append(id)
                    w.props[id].active = false
                    w.solid[World.index(t.x, t.y)] = false
                }
            }
            place(&w, .pedestal, sc, variant: k)
            for q in 0..<4 {
                let a = toVillage + .pi / 4 + Float(q) * .pi / 2
                let t = Tile(sc.x + Int((cos(a) * 5.5).rounded()), sc.y + Int((sin(a) * 5.5).rounded()))
                place(&w, .torch, t)
            }
            w.shrines.append(shrine)
        }

        // 6. The village itself.
        place(&w, .greatLantern, c)
        var houses = 0, tries = 0
        while houses < 5 && tries < 400 {
            tries += 1
            let a = rng.range(0, 2 * .pi)
            let t = Tile(c.x + Int((cos(a) * 8.6).rounded()) - 1, c.y + Int((sin(a) * 7.8).rounded()))
            let footprint = (0..<2).flatMap { dy in (0..<4).map { Tile(t.x + $0, t.y + dy) } }
            // Leave room for the roof above, the doorstep below and the neighbours.
            let margin = (-3..<4).flatMap { dy in (-1..<5).map { Tile(t.x + $0, t.y + dy) } }
            let pathClear = footprint.allSatisfy { w.ground($0) == .meadow && w.prop($0) == nil }
            let roomy = margin.allSatisfy { q in w.prop(q).map { w.props[$0].kind != .house } ?? true }
            guard pathClear, roomy else { continue }
            let id = place(&w, .house, t, variant: houses)
            for q in footprint {
                w.solid[World.index(q.x, q.y)] = true
                w.propAt[World.index(q.x, q.y)] = Int32(id)
            }
            for q in margin { reserved[World.index(q.x, q.y)] = true }
            houses += 1
        }
        // A house three tiles south would hide whatever stands here.
        func inView(_ t: Tile) -> Bool {
            (1...3).allSatisfy { dy in w.prop(Tile(t.x, t.y + dy)).map { w.props[$0].kind != .house } ?? true }
        }
        for (k, sc) in centers.enumerated() {
            let dir = (sc.center - c.center).normalized
            let laterals: [Float] = [2.6, -2.6, 3.6, -3.6], distances: [Float] = [5, 6, 4.2, 7, 8, 9, 10]
            for n in 0..<(distances.count * laterals.count) {
                let out = distances[n / 4], lateral = laterals[n % 4]
                let t = Tile(c.center + dir * (out * 16) + dir.perpendicular * (lateral * 16))
                guard w.prop(t) == nil, w.ground(t) == .meadow, inView(t) else { continue }
                let id = place(&w, .sign, t)
                let b = shrineBiomes[k]
                w.signText[id] = "\(b.name), \(compass(dir)). Follow the path. Mind the dark."
                break
            }
        }
        // Villagers stand on open grass near the lantern.
        while w.npcTiles.count < 4 {
            let a = Float(w.npcTiles.count) * .pi / 2 + rng.range(0.3, 1.2)
            let r = rng.range(3.5, 5.5)
            let t = Tile(c.x + Int((cos(a) * r).rounded()), c.y + Int((sin(a) * r).rounded()))
            if w.prop(t) == nil && inView(t) && !w.npcTiles.contains(t) { w.npcTiles.append(t) }
        }

        // Houses trade places until everyone lives as near as can be to where they
        // stand. `Scenery.houses` is in the order of the villagers, then the barn.
        let homes = w.props.indices.filter { w.props[$0].kind == .house }
        func walk(_ house: Int, _ resident: Int) -> Float {
            guard resident < w.npcTiles.count else { return 0 }
            let t = w.props[house].tile
            return Tile(t.x + 2, t.y + 2).distance(to: w.npcTiles[resident])
        }
        for _ in homes {
            for i in homes {
                for j in homes where j < i {
                    let a = w.props[i].variant, b = w.props[j].variant
                    if walk(i, b) + walk(j, a) < walk(i, a) + walk(j, b) {
                        w.props[i].variant = b
                        w.props[j].variant = a
                    }
                }
            }
        }

        // 7. Scenery.
        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) {
                let i = World.index(x, y), t = Tile(x, y)
                guard !reserved[i], w.propAt[i] < 0 else { continue }
                let g = w.ground[i], b = w.biome[i]
                guard g == b.ground || g == .sand else { continue }
                let density = noise.fbm(Float(x) * 0.13 + 400, Float(y) * 0.13)
                let roll = rng.unit()
                if g == .sand {
                    if roll < 0.03 { place(&w, .rock, t, variant: rng.int(0..<3)) }
                    continue
                }
                let villageEdge = t.distance(to: c) < 11
                let treeChance: Float = villageEdge ? 0.04 : density > 0.56 ? 0.55 : density > 0.48 ? 0.2 : 0.05
                let staggered = (x + y) & 1 == 0
                if roll < treeChance && (staggered || roll < 0.03) {
                    place(&w, rng.chance(0.04) ? .stump : .tree, t, variant: rng.int(0..<4))
                } else if rng.chance(0.025) {
                    place(&w, .rock, t, variant: rng.int(0..<3))
                } else if rng.chance(0.04) {
                    place(&w, .bush, t, variant: rng.int(0..<3))
                } else {
                    let lush = noise.value(Float(x) * 0.22 + 900, Float(y) * 0.22)
                    if lush > 0.62 && rng.chance(0.75) {
                        place(&w, .tallGrass, t, variant: rng.int(0..<3))
                    } else if rng.chance(b == .meadow ? 0.10 : 0.05) {
                        place(&w, .flower, t, variant: rng.int(0..<4))
                    }
                }
            }
        }

        // 8. Chests and wandering monsters go only where the player can walk.
        let dist = w.distances(from: Tile(c.x, c.y + 2))
        var open: [Tile] = []
        for y in 0..<size {
            for x in 0..<size {
                let t = Tile(x, y), i = World.index(x, y)
                let inShrine = centers.contains { $0.distance(to: t) < 11 }
                if dist[i] > 0 && !inShrine && t.distance(to: c) > 14 && !w.blocksWalk(t) { open.append(t) }
            }
        }
        var chests: [Tile] = []
        for _ in 0..<600 where chests.count < 9 && !open.isEmpty {
            let t = open[rng.int(0..<open.count)]
            guard !reserved[World.index(t.x, t.y)], w.prop(t) == nil,
                  chests.allSatisfy({ $0.distance(to: t) > 14 }) else { continue }
            // A chest in a one-tile corridor would cut the map in two.
            guard w.openAround(t) else { continue }
            place(&w, .chest, t)
            chests.append(t)
        }
        for _ in 0..<2500 where w.spawns.count < 120 && !open.isEmpty {
            let t = open[rng.int(0..<open.count)]
            guard !w.blocksWalk(t), w.spawns.allSatisfy({ $0.tile.distance(to: t) > 3.5 }) else { continue }
            let b = w.biome(t), r = rng.unit()
            let kind: EnemyKind
            switch b {
            case .meadow: kind = .slime
            case .autumn: kind = r < 0.5 ? .slime : r < 0.8 ? .bat : .husk
            case .fen: kind = r < 0.45 ? .slime : r < 0.85 ? .husk : .bat
            case .snow: kind = r < 0.4 ? .bat : r < 0.75 ? .slime : .golem
            }
            w.spawns.append(Spawn(kind: kind, tile: t, biome: b))
        }
        decorate(&w, reserved: reserved)
    }

    /// Lamps, ruins, clutter and small growth. This comes last and has its own
    /// random numbers, so it never changes where anything important is.
    private static func decorate(_ w: inout World, reserved: [Bool]) {
        var rng = RNG(seed: w.seed ^ 0xDEC0)
        let c = w.village
        let busy = Set(w.spawns.map { $0.tile }), homes = w.npcTiles, shrines = w.shrines.map { $0.center }
        /// Blocking a tile whose eight neighbours are all open can never cut a route.
        func roomy(_ t: Tile) -> Bool {
            guard w.prop(t) == nil || w.props[w.prop(t)!].kind == .flower, !busy.contains(t),
                  homes.allSatisfy({ $0.distance(to: t) > 2.2 }), shrines.allSatisfy({ $0.distance(to: t) > 10.5 }) else { return false }
            return w.openAround(t)
        }

        /// Nor can swapping one obstacle for another.
        func replaceable(_ t: Tile) -> Bool {
            guard let id = w.prop(t), shrines.allSatisfy({ $0.distance(to: t) > 9 }) else { return false }
            return [.tree, .rock, .bush, .stump].contains(w.props[id].kind)
        }

        // Lamps around the green, then along every path.
        var lamps: [Tile] = []
        for q in 0..<4 {
            let a = Float(q) * .pi / 2 + .pi / 4
            for r in [5.5, 6.5, 4.8, 7.2] as [Float] {
                let t = Tile(c.x + Int((cos(a) * r).rounded()), c.y + Int((sin(a) * r).rounded()))
                if roomy(t) { place(&w, .lamp, t); lamps.append(t); break }
            }
        }
        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) {
                let t = Tile(x, y)
                guard w.ground(t) == w.biome(t).ground, t.distance(to: c) > 9,
                      t.neighbors.contains(where: { w.ground($0) == .path }),
                      lamps.allSatisfy({ $0.distance(to: t) > 7.5 }), roomy(t) || replaceable(t) else { continue }
                place(&w, .lamp, t)
                lamps.append(t)
            }
        }

        // Barrels, crates and hay near the houses.
        for h in w.props where h.kind == .house {
            for (dx, dy) in [(-1, 2), (4, 2), (5, 1), (-2, 1)] where rng.chance(0.6) {
                let t = Tile(h.tile.x + dx, h.tile.y + dy)
                if w.ground(t) == .meadow && roomy(t) { place(&w, .clutter, t) }
            }
        }

        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) {
                let t = Tile(x, y), i = World.index(x, y), g = w.ground[i], b = w.biome[i]
                let roll = rng.unit(), pick = rng.unit()
                guard w.propAt[i] < 0 else { continue }
                if g == .water {
                    let nearLand = t.neighbors.contains { w.ground($0) == b.ground }
                    let calm = t.distance(to: c) < 46
                    if nearLand && calm && b != .snow && roll < (b == .fen ? 0.5 : 0.28) { place(&w, .reeds, t) }
                    else if calm && roll < (b == .fen ? 0.34 : b == .snow ? 0.22 : 0.14) { place(&w, .floating, t) }
                } else if g == b.ground || g == .sand {
                    if g != .sand && t.distance(to: c) > 13 && roll < 0.012 && !reserved[i] && roomy(t) {
                        place(&w, pick < 0.5 ? .ruin : .ember, t)
                    } else if roll > 0.93 {
                        place(&w, .litter, t)
                    }
                }
            }
        }
    }

    @discardableResult
    private static func place(_ w: inout World, _ kind: PropKind, _ t: Tile, variant: Int = 0) -> Int {
        let i = World.index(t.x, t.y), id = w.props.count
        w.props.append(Prop(kind: kind, tile: t, biome: w.biome[i], variant: variant))
        w.propAt[i] = Int32(id)
        switch kind {
        case .tallGrass, .flower, .litter, .reeds, .floating: break
        default: w.solid[i] = true
        }
        return id
    }

    private static func forDisc(_ c: Tile, _ r: Float, _ body: (Tile, Float) -> Void) {
        let n = Int(r.rounded(.up))
        for dy in -n...n {
            for dx in -n...n {
                let d = Float(dx * dx + dy * dy).squareRoot()
                if d <= r && World.contains(c.x + dx, c.y + dy) { body(Tile(c.x + dx, c.y + dy), d) }
            }
        }
    }

    static func compass(_ d: Vec2) -> String {
        let names = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
        let i = Int((d.angle / (.pi / 4)).rounded())
        return names[(i + 8) % 8]
    }
}
