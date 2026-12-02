import XCTest
@testable import EmberwickCore

final class WorldTests: XCTestCase {
    func testSameSeedBuildsSameWorld() {
        let a = World(seed: 42), b = World(seed: 42), c = World(seed: 43)
        XCTAssertEqual(a.ground, b.ground)
        XCTAssertEqual(a.propAt, b.propAt)
        XCTAssertNotEqual(a.ground, c.ground)
    }

    func testEveryWorldIsCompletable() {
        for seed in UInt64(1)...60 {
            let w = World(seed: seed)
            XCTAssertEqual(w.shrines.count, 3)
            XCTAssertEqual(Set(w.shrines.map(\.biome)).count, 3)
            XCTAssertEqual(w.props.count { $0.kind == .house }, 5, "seed \(seed)")
            XCTAssertEqual(w.npcTiles.count, 4)
            XCTAssertEqual(w.props.count { $0.kind == .sign }, 3, "seed \(seed)")
            XCTAssertGreaterThan(w.spawns.count, 40, "seed \(seed)")
            let home = Tile(w.village.x, w.village.y + 2)
            XCTAssertFalse(w.blocksWalk(home), "seed \(seed)")
            let d = w.distances(from: home)
            func reachable(_ t: Tile) -> Bool {
                [(0, 1), (1, 0), (0, -1), (-1, 0)].contains { d[World.index(t.x + $0.0, t.y + $0.1)] >= 0 }
            }
            for s in w.shrines { XCTAssertTrue(reachable(s.center), "seed \(seed): \(s.biome) is cut off") }
            for t in w.npcTiles { XCTAssertTrue(reachable(t), "seed \(seed): villager is cut off") }
            for p in w.props where p.kind == .chest { XCTAssertTrue(reachable(p.tile), "seed \(seed): chest is cut off") }
        }
    }

    func testClosedGatesSealTheArena() {
        for seed in UInt64(1)...20 {
            var w = World(seed: seed)
            for i in w.shrines.indices {
                let inside = Tile(w.shrines[i].center.x, w.shrines[i].center.y + 2)
                let home = World.index(w.village.x, w.village.y + 2)
                XCTAssertGreaterThanOrEqual(w.distances(from: inside)[home], 0)
                w.setGates(shrine: i, closed: true)
                XCTAssertEqual(w.distances(from: inside)[home], -1, "seed \(seed): arena \(i) leaks")
                w.setGates(shrine: i, closed: false)
            }
        }
    }
}
