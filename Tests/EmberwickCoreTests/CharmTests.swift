import XCTest
@testable import EmberwickCore

final class CharmTests: XCTestCase {
    private func started(seed: UInt64 = 7, size: Int = smallIsland) -> Game {
        let g = Game(seed: seed, size: size)
        g.enter(.playing)
        return g
    }

    private func site(_ g: Game, _ c: Charm) -> Int { g.world.charms.firstIndex { $0.charm == c }! }

    // MARK: - Where they are

    func testEveryIslandHasAllOfThem() {
        for (size, seeds) in [(smallIsland, 1...200), (224, 1...8), (World.standardSize, 1...8)] {
            for seed in seeds {
                let w = World(seed: UInt64(seed), size: size), at = "seed \(seed), size \(size)"
                XCTAssertEqual(w.charms.map(\.charm), Charm.allCases, at)
                let d = w.distances(from: Tile(w.village.x, w.village.y + 2))
                for s in w.charms {
                    XCTAssertEqual(w.prop(s.tile), s.chest, at)
                    XCTAssertTrue(s.tile.neighbors.contains { d[$0] >= 0 }, "\(at): \(s.charm) is cut off")
                    guard let p = s.puzzle else { continue }
                    XCTAssertEqual(p.stones.count, p.plates.count)
                    XCTAssertFalse(w.spawns.contains { p.contains($0.tile) }, at)
                    for x in StonePuzzle.door { XCTAssertGreaterThanOrEqual(d[Tile(p.corner.x + x, p.corner.y + StonePuzzle.rows)], 0, "\(at): nobody gets in") }
                }
            }
        }
    }

    // MARK: - The puzzle

    private struct Push { let stone: Tile, dx: Int, dy: Int }

    /// The fewest pushes.
    private func solution(_ w: World, _ p: StonePuzzle, from start: Tile) -> [Push]? {
        let ways = [(1, 0), (-1, 0), (0, 1), (0, -1)], plates = Set(p.plates), homes = Set(p.stones.map(\.home))
        func free(_ t: Tile, _ stones: Set<Tile>) -> Bool { p.contains(t) && !stones.contains(t) && (homes.contains(t) || !w.blocksWalk(t)) }
        func region(_ from: Tile, _ stones: Set<Tile>) -> Set<Tile> {
            var seen: Set = [from], open = [from]
            while let t = open.popLast() {
                for (dx, dy) in ways { let n = Tile(t.x + dx, t.y + dy); if free(n, stones), seen.insert(n).inserted { open.append(n) } }
            }
            return seen
        }
        struct Key: Hashable { let stones: Set<Tile>, at: Int }
        func key(_ s: Set<Tile>, _ r: Set<Tile>) -> Key { Key(stones: s, at: r.map { $0.y * w.size + $0.x }.min()!) }
        var queue: [(Set<Tile>, Set<Tile>, [Push])] = [(homes, region(start, homes), [])], next = 0
        var seen: Set = [key(queue[0].0, queue[0].1)]
        while next < queue.count {
            let (stones, here, path) = queue[next]
            next += 1
            if stones == plates { return path }
            for s in stones {
                for (dx, dy) in ways where here.contains(Tile(s.x - dx, s.y - dy)) && free(Tile(s.x + dx, s.y + dy), stones) {
                    let after = stones.subtracting([s]).union([Tile(s.x + dx, s.y + dy)]), r = region(s, after)
                    if seen.insert(key(after, r)).inserted { queue.append((after, r, path + [Push(stone: s, dx: dx, dy: dy)])) }
                }
            }
        }
        return nil
    }

    private func calm(_ g: Game, _ input: Input = Input()) {
        g.enemies = []
        g.player.hp = g.player.maxHP
        g.update(input)
        _ = g.drainSounds()
    }

    private func walk(_ g: Game, to t: Tile, in p: StonePuzzle) {
        let d = { () -> [Tile: Int] in
            var d = [t: 0], open = [t], i = 0
            while i < open.count {
                for n in open[i].neighbors where p.contains(n) && !g.world.blocksWalk(n) && d[n] == nil { d[n] = d[open[i]]! + 1; open.append(n) }
                i += 1
            }
            return d
        }()
        for _ in 0..<1500 {
            let here = Tile(g.player.pos), goal: Tile
            if here == t { goal = t } else { goal = here.neighbors.filter { d[$0] != nil }.min { d[$0]! < d[$1]! } ?? t }
            let to = goal.center - g.player.pos
            if goal == t && to.length < 1.5 { return }
            calm(g, Input(move: to.length < 2 ? to * 0.4 : to.normalized))
        }
    }

    func testEveryRoomCanBeSolvedOnFoot() {
        var rooms: Set<[Tile]> = []
        for seed in UInt64(1)...40 where rooms.count < StonePuzzle.rooms.count * 2 {
            let g = started(seed: seed), k = site(g, .feather)
            guard let p = g.world.charms[k].puzzle else { return XCTFail() }
            let shape = p.stones.map { Tile($0.home.x - p.corner.x, $0.home.y - p.corner.y) }
            guard rooms.insert(shape).inserted else { continue }
            let start = Tile(p.corner.x + 4, p.corner.y + StonePuzzle.rows - 1)
            g.player.pos = start.center
            guard let path = solution(g.world, p, from: start) else { XCTFail("seed \(seed): no solution"); continue }
            XCTAssertTrue((8...14).contains(path.count), "\(path.count) pushes")
            for push in path {
                XCTAssertFalse(g.world.charms[k].free)
                walk(g, to: Tile(push.stone.x - push.dx, push.stone.y - push.dy), in: p)
                let id = g.world.prop(push.stone), before = g.player.pos
                var n = 0
                while n < 90, g.world.prop(push.stone) == id { calm(g, Input(move: Vec2(Float(push.dx), Float(push.dy)))); n += 1 }
                XCTAssertLessThan(n, 60, "seed \(seed): the stone does not move, pushed from \(before)")
                for _ in 0..<20 { calm(g) }
                XCTAssertEqual(g.world.prop(Tile(push.stone.x + push.dx, push.stone.y + push.dy)), id, "seed \(seed): one tile at a time")
            }
            XCTAssertTrue(g.world.charms[k].free, "seed \(seed)")
            for _ in 0..<100 { calm(g) }
            XCTAssertEqual(g.world.charms[k].thorns, 0)
            // Solved is solved.
            g.player.pos = g.villageRespawn
            for _ in 0..<100 { calm(g) }
            XCTAssertTrue(g.world.charms[k].puzzle!.plates.allSatisfy { g.world.blocksWalk($0) })
        }
        XCTAssertEqual(rooms.count, StonePuzzle.rooms.count * 2, "every room, and its mirror image")
    }

    func testStonesGoHome() throws {
        let g = started(), k = site(g, .feather), p = try XCTUnwrap(g.world.charms[k].puzzle)
        func push() {
            for s in p.stones where !g.strayed(k) {
                let below = Tile(s.home.x, s.home.y + 1), above = Tile(s.home.x, s.home.y - 1)
                guard !g.world.blocksWalk(below), !g.world.blocksWalk(above) else { continue }
                g.player.pos = below.center
                for _ in 0..<40 where !g.strayed(k) { calm(g, Input(move: Vec2(0, -1))) }
            }
            XCTAssertTrue(g.strayed(k))
        }
        push()
        // It stays as long as somebody is there, and a continued journey starts with all of them at home and nobody inside of one.
        for _ in 0..<200 { calm(g) }
        XCTAssertTrue(g.strayed(k))
        for s in p.stones {
            g.player.pos = s.home.center
            let h = try XCTUnwrap(Game(saved: g.save()))
            h.begin()
            XCTAssertFalse(h.strayed(k))
            XCTAssertFalse(h.world.blocked(h.player.pos, half: Player.half, flying: false))
        }
        g.player.pos = g.villageRespawn
        for _ in 0..<100 { calm(g) }
        XCTAssertFalse(g.strayed(k))
        XCTAssertFalse(g.world.charms[k].free)
        // Or at the chest, on request.
        push()
        g.player.pos = g.world.charms[k].tile.center + Vec2(0, 16)
        g.openCharm(k)
        for _ in 0..<10 where g.phase == .dialogue { calm(g, Input(held: .interact)); calm(g) }
        XCTAssertFalse(g.strayed(k))
        XCTAssertTrue(g.world.props[g.world.charms[k].chest].active)
        XCTAssertFalse(g.world.blocked(g.player.pos, half: Player.half, flying: false))
    }

    // MARK: - The guards

    func testGuardsHaveToBeBeaten() {
        for c in [Charm.whirlwind, .glassHeart] {
            let g = started(), k = site(g, c), at = g.world.charms[k].tile.center + Vec2(0, 20)
            g.player.pos = at
            g.openCharm(k)
            XCTAssertTrue(g.player.charms.isEmpty)
            g.dialogue = nil
            g.enter(.playing)
            for _ in 0..<90 { g.player.hp = 8; g.update(Input()) }
            XCTAssertEqual(g.activeSite, k)
            XCTAssertTrue(g.enemies.contains { $0.site == k })
            // Running away starts it over.
            g.player.pos = g.villageRespawn
            g.update(Input())
            XCTAssertNil(g.activeSite)
            XCTAssertFalse(g.enemies.contains { $0.site == k })
            g.player.pos = at
            for _ in 0..<900 where !g.world.charms[k].free {
                g.player.hp = 8
                g.player.pos = at
                g.enemies.removeAll { $0.site == k && $0.state != .spawning }
                g.update(Input())
            }
            XCTAssertTrue(g.world.charms[k].free)
            XCTAssertNil(g.activeSite)
            g.openCharm(k)
            XCTAssertEqual(g.player.charms, [c])
            XCTAssertNil(g.player.charm, "not before saying yes")
        }
    }

    // MARK: - Wearing them

    func testEachGivesAndTakes() {
        let g = started()
        g.player.hp = 8
        g.wear(.feather)
        XCTAssertEqual([g.player.hp, g.player.maxHP], [6, 6])
        g.wear(.glassHeart)
        XCTAssertEqual([g.player.hp, g.player.maxHP], [4, 4])
        g.gainHeart()
        XCTAssertEqual(g.player.maxHP, 6, "a heart and a half is two")
        let reach = g.player.reach
        g.wear(.whirlwind)
        XCTAssertEqual(g.player.maxHP, 10)
        XCTAssertLessThan(g.player.reach, reach)
        XCTAssertEqual(g.player.chargeTime * 2, Player.chargeFrames)
        g.wear(nil)
        XCTAssertEqual([g.player.maxHP, g.player.chargeTime], [10, Player.chargeFrames])

        func rolled(_ c: Charm?) -> Float {
            let h = started()
            h.player.charm = c
            h.player.pos = h.villageRespawn
            let from = h.player.pos
            calm(h, Input(move: Vec2(0, 1), held: .roll))
            while h.player.roll > 0 { calm(h, Input(move: Vec2(0, 1))) }
            return h.player.pos.distance(to: from)
        }
        XCTAssertGreaterThan(rolled(.feather), rolled(nil) * 1.15)
    }

    /// Only with the stick and the buttons, as with a finger on the list.
    func testChangingAtTheLantern() {
        let g = started()
        func press(_ b: Buttons) { calm(g, Input(held: b)); calm(g) }
        func lean(_ y: Float) { calm(g, Input(move: Vec2(0, y))); calm(g, Input(move: Vec2(0, y))); calm(g) }
        func open() { g.touchLantern(); for _ in 0..<12 where !(g.offersCharms && g.dialogue!.shown >= g.dialogue!.pages[g.dialogue!.page].count) { press(.interact) } }
        g.touchLantern()
        XCTAssertNil(g.dialogue?.offer)
        g.player.charms = [.feather, .glassHeart]
        open()
        XCTAssertTrue(g.offersCharms)
        XCTAssertEqual(g.wardrobe.charms, [.feather, .glassHeart, nil])
        XCTAssertEqual(g.wardrobe.choice, 2, "starts with what is worn")
        lean(-1)
        XCTAssertEqual(g.wardrobe.choice, 1, "one at a time")
        press(.interact)
        XCTAssertEqual(g.player.charm, .glassHeart)
        open()
        lean(-1); lean(-1); lean(-1)
        XCTAssertEqual(g.wardrobe.choice, 0)
        press(.roll)
        XCTAssertEqual(g.player.charm, .glassHeart, "no changes nothing")
        // Whoever is asked to light it and is not ready can still change.
        g.player.embers = [.autumn, .fen, .snow]
        g.touchLantern()
        for _ in 0..<12 where !g.offersCharms { press(.roll) }
        XCTAssertTrue(g.offersCharms)
        XCTAssertFalse(g.bossActive)
    }

    // MARK: - Saves

    func testCharmsAreSaved() throws {
        let g = started(), k = site(g, .feather)
        g.player.charms = [.feather, .whirlwind]
        g.wear(.feather)
        g.world.props[g.world.charms[k].chest].active = false
        g.unseal(k)
        g.unseal(site(g, .glassHeart))
        let h = try XCTUnwrap(Game(saved: g.save()))
        XCTAssertEqual(h.player.charms, g.player.charms)
        XCTAssertEqual(h.player.charm, .feather)
        XCTAssertEqual([h.player.vessel, h.player.maxHP], [8, 6])
        XCTAssertEqual(h.world.charms.map(\.free), [true, true, true])
        XCTAssertEqual(h.world.charms.map { h.world.props[$0.chest].active }, [false, false, true])
        h.begin()
        let after = try XCTUnwrap(Game(saved: h.save()))
        after.begin()
        XCTAssertEqual(h.save(), after.save())
    }

    /// From before there were any, or from somebody who plays with the file.
    func testOtherSaves() throws {
        let g = started(), lines = String(decoding: g.save(), as: UTF8.self).split(separator: "\n").filter { !$0.hasPrefix("charms") && !$0.hasPrefix("freed") }.joined(separator: "\n")
        let old = try XCTUnwrap(Game(saved: Array((lines + "\n").utf8)))
        XCTAssertNil(old.player.charm)
        XCTAssertEqual([old.player.hp, old.player.maxHP], [8, 8])
        XCTAssertFalse(old.world.charms.contains { $0.free })
        for bad in ["charms 2 0 1", "charms 99 -5 1000000", "charms", "charms -1", "freed -1 7 99", "charms x"] {
            let h = Game(saved: Array((lines + "\n" + bad + "\n").utf8))
            h?.begin()
            for _ in 0..<5 { h?.update(Input()) }
            XCTAssertNil(h?.player.charm, bad)
        }
    }
}
