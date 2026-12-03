import XCTest
@testable import EmberwickCore

/// Most tests do not need a large island, and this one is ready in a few milliseconds.
let smallIsland = World.sizes.lowerBound

final class WorldTests: XCTestCase {
    func testSameSeedBuildsSameWorld() {
        let a = World(seed: 42, size: smallIsland), b = World(seed: 42, size: smallIsland), c = World(seed: 43, size: smallIsland)
        XCTAssertEqual(a.ground, b.ground)
        XCTAssertEqual(a.propAt, b.propAt)
        XCTAssertNotEqual(a.ground, c.ground)
    }

    func testEveryWorldIsCompletable() {
        for seed in UInt64(1)...60 {
            let w = World(seed: seed, size: smallIsland)
            XCTAssertEqual(w.shrines.count, 3)
            XCTAssertEqual(Set(w.shrines.map(\.biome)).count, 3)
            XCTAssertEqual(w.props.count { $0.kind == .house && $0.variant < Scenery.firstHut }, 5, "seed \(seed)")
            XCTAssertEqual(w.npcTiles.count, 8, "seed \(seed): no room for every hut")
            XCTAssertEqual(w.props.count { $0.kind == .sign }, 4, "seed \(seed)")
            XCTAssertGreaterThan(w.spawns.count, 40, "seed \(seed)")
            let home = Tile(w.village.x, w.village.y + 2)
            XCTAssertFalse(w.blocksWalk(home), "seed \(seed)")
            let d = w.distances(from: home)
            func reachable(_ t: Tile) -> Bool { t.neighbors.contains { d[$0] >= 0 } }
            for s in w.shrines { XCTAssertTrue(reachable(s.center), "seed \(seed): \(s.biome) is cut off") }
            for t in w.npcTiles { XCTAssertTrue(reachable(t), "seed \(seed): villager is cut off") }
            for p in w.props where p.kind == .chest { XCTAssertTrue(reachable(p.tile), "seed \(seed): chest is cut off") }
        }
    }

    /// Larger islands are the same game with more room, not the same island in more sea.
    func testLargeIslandsGrowInEveryWay() {
        let small = World(seed: 5, size: smallIsland)
        func land(_ w: World) -> Int { w.ground.cells.count { $0 != .water } }
        for size in [224, World.standardSize] {
            for seed in UInt64(1)...4 {
                let w = World(seed: seed, size: size), times = Double(w.plan.area)
                XCTAssertEqual(w.size, size)
                XCTAssertGreaterThan(Double(land(w)), Double(land(small)) * times * 0.6)
                XCTAssertGreaterThan(Double(w.spawns.count), Double(w.plan.monsters) * 0.95)
                XCTAssertEqual(w.props.count { $0.kind == .chest && $0.variant == 0 }, w.plan.chests)
                XCTAssertEqual(w.props.count { $0.kind == .house && $0.variant < Scenery.firstHut }, 5)
                // The village meadow grows more slowly, because the village does not grow.
                for b in [Biome.autumn, .fen, .snow] { XCTAssertGreaterThan(Double(w.biome.cells.count { $0 == b }), 12_000 * times / 25, "\(b)") }
                let d = w.distances(from: Tile(w.village.x, w.village.y + 2))
                for p in w.props where [.chest, .pedestal].contains(p.kind) {
                    XCTAssertTrue(p.tile.neighbors.contains { d[$0] >= 0 }, "seed \(seed): \(p.kind) is cut off")
                }
            }
        }
    }

    /// Bridges are straight, cross water, and can be walked from one end to the other.
    func testBridgesCrossWater() {
        var lands: Set<Biome> = []
        for (size, seeds) in [(smallIsland, 1...30), (World.standardSize, 1...6)] {
            for seed in seeds {
                let w = World(seed: UInt64(seed), size: size), what = "seed \(seed), size \(size)"
                let planks = w.ground.cells.count { $0 == .plank }
                XCTAssertEqual(planks, w.bridges.reduce(0) { $0 + $1.length * Bridge.width }, "\(what): stray planks")
                for b in w.bridges {
                    lands.insert(b.land)
                    XCTAssertTrue(b.length.isMultiple(of: 2) && b.length >= 4, what)
                    let beside = (1..<(b.length - 1)).flatMap { [b.at($0, -1), b.at($0, Bridge.width)] }
                    XCTAssertGreaterThan(beside.count { w.ground($0) == .water }, beside.count / 3, "\(what): \(b.tile) stands on land")
                    var p = (b.at(0, 0).center + b.at(0, 1).center) * 0.5
                    let goal = (b.at(b.length - 1, 0).center + b.at(b.length - 1, 1).center) * 0.5, way = (goal - p).normalized
                    for end in [p - way * 16, goal + way * 16] { XCTAssertFalse(w.blocksWalk(Tile(end)), "\(what): \(b.tile) leads nowhere") }
                    w.move(&p, by: goal - p, half: Player.half)
                    XCTAssertLessThan(p.distance(to: goal), 1, "\(what): \(b.tile) is blocked")
                }
            }
        }
        XCTAssertEqual(lands.count, 4, "every land has some")
    }

    func testEveryLandHidesAHutThatCanBeReached() {
        for (size, seeds) in [(smallIsland, 1...40), (World.standardSize, 1...6)] {
            for seed in seeds {
                let w = World(seed: UInt64(seed), size: size), d = w.distances(from: Tile(w.village.x, w.village.y + 2))
                XCTAssertEqual(w.huts.map { w.biome($0) }, Biome.allCases, "seed \(seed), size \(size)")
                for (hut, trader) in zip(w.huts, w.npcTiles.dropFirst(4)) {
                    let what = "seed \(seed), size \(size), \(w.biome(hut))"
                    XCTAssertGreaterThan(d[trader], 0, "\(what): the trader is cut off")
                    var near = Float.infinity
                    w.ground.forEachTile { t in if w.ground[t] == .path { near = min(near, t.distance(to: hut)) } }
                    // Out of view from the path, where the island has room for that.
                    XCTAssertGreaterThan(near, size == smallIsland ? 5 : 18, what)
                    for s in w.spawns { XCTAssertGreaterThan(s.tile.distance(to: hut), 10, what) }
                }
            }
        }
    }

    func testEveryVillagerHasAHouseNearby() {
        for seed in UInt64(1)...60 {
            let w = World(seed: seed, size: smallIsland)
            let houses = w.props.filter { $0.kind == .house && $0.variant < Scenery.firstHut }
            XCTAssertEqual(houses.map(\.variant).sorted(), [0, 1, 2, 3, 4], "seed \(seed)")
            for (role, spot) in w.npcTiles.prefix(4).enumerated() {
                let door = houses.first { $0.variant == role }!.tile
                XCTAssertLessThan(Tile(door.x + 2, door.y + 2).distance(to: spot), 13, "seed \(seed): villager \(role) lives far away")
            }
        }
    }

    /// Pushing straight at a trunk or a post must carry you past it.
    func testTreesAndTorchesAreEasyToGetAround() {
        var tried = 0
        for seed in UInt64(1)...5 {
            let w = World(seed: seed, size: smallIsland)
            for p in w.props where [.tree, .lamp, .torch].contains(p.kind) {
                // Only ones that stand alone, so that there is a way around.
                let t = p.tile
                let alone = (-2...2).allSatisfy { dy in (-2...2).allSatisfy { dx in
                    dx == 0 && dy == 0 || !w.blocksWalk(Tile(t.x + dx, t.y + dy)) } }
                guard alone else { continue }
                tried += 1
                for dir in [Vec2(1, 0), Vec2(-1, 0), Vec2(0, 1), Vec2(0, -1)] {
                    for off in stride(from: Float(-8), through: 8, by: 2) {
                        var q = t.center + Vec2(0, 3) - dir * 20 + dir.perpendicular * off
                        let start = q
                        for _ in 0..<50 { w.slip(&q, by: dir * 1.35, half: Player.half) }
                        let gone = (q - start).x * dir.x + (q - start).y * dir.y
                        XCTAssertGreaterThan(gone, 36, "seed \(seed): caught on a \(p.kind) at \(t) going \(dir), \(off) off")
                    }
                }
            }
        }
        XCTAssertGreaterThan(tried, 20)
    }

    /// Nor may anyone squeeze out of a closed arena, however they push.
    func testNobodySlipsOutOfTheArena() {
        for seed in UInt64(1)...5 {
            var w = World(seed: seed, size: smallIsland)
            for i in w.shrines.indices {
                w.setGates(shrine: i, closed: true)
                let c = w.shrines[i].center.center
                for k in 0..<90 {
                    var p = c + Vec2(0, 30)
                    for s in 0..<240 {
                        w.slip(&p, by: Vec2(angle: Float(k) / 90 * 2 * .pi + Float(s % 60) * 0.02 - 0.6, length: 3.4), half: Player.half)
                    }
                    XCTAssertLessThan(p.distance(to: c), Shrine.radius * 16 + 8, "seed \(seed): escaped arena \(i)")
                }
            }
        }
    }

    /// The wall is round, but paths are found on square tiles. Both must agree.
    func testShrinesCanBeEnteredOnlyThroughTheGate() {
        for seed in UInt64(1)...10 {
            let w = World(seed: seed, size: smallIsland)
            for s in w.shrines {
                let c = s.center.center
                for k in 0..<120 {
                    let way = Vec2(angle: Float(k) / 120 * 2 * .pi)
                    var p = c + way * 95
                    w.move(&p, by: way * 40, half: Player.half)
                    let through = p.distance(to: c) > Shrine.wallOuter
                    let off = abs(angleDelta(way.angle, s.gate.angle))
                    if off < 0.18 { XCTAssertTrue(through, "seed \(seed): the gate is blocked") }
                    if off > 0.32 { XCTAssertFalse(through, "seed \(seed): a hole in the wall") }
                }
            }
        }
    }

    func testClosedGatesSealTheArena() {
        for seed in UInt64(1)...20 {
            var w = World(seed: seed, size: smallIsland)
            for i in w.shrines.indices {
                let inside = Tile(w.shrines[i].center.x, w.shrines[i].center.y + 2)
                let home = Tile(w.village.x, w.village.y + 2)
                XCTAssertGreaterThanOrEqual(w.distances(from: inside)[home], 0)
                w.setGates(shrine: i, closed: true)
                XCTAssertEqual(w.distances(from: inside)[home], -1, "seed \(seed): arena \(i) leaks")
                w.setGates(shrine: i, closed: false)
            }
        }
    }
}
