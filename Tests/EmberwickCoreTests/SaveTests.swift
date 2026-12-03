import XCTest
@testable import EmberwickCore

final class SaveTests: XCTestCase {
    /// A journey with a bit of everything in it.
    private func traveled() -> Game {
        let g = Game(seed: 7, size: smallIsland)
        var bot = Autopilot()
        while g.stats.shrines.isEmpty || g.player.embers.isEmpty || g.phase != .playing || g.activeShrine != nil { g.update(bot.input(for: g)) }
        g.player.hp = 3
        g.player.potions = 2
        g.world.props[g.world.props.firstIndex { $0.kind == .chest }!].active = false
        g.pickups.append(Pickup(kind: .purse(31), pos: g.player.pos + Vec2(0, 40), vel: .zero))
        return g
    }

    func testAJourneyCanBeContinued() throws {
        let a = traveled(), b = try XCTUnwrap(Game(saved: a.save()))
        XCTAssertEqual(b.phase, .title)
        XCTAssertTrue(b.hasSave)
        b.begin()
        XCTAssertEqual(b.seed, a.seed)
        XCTAssertEqual(b.world.ground, a.world.ground)
        XCTAssertLessThan(b.player.pos.distance(to: a.player.pos), 2)
        XCTAssertLessThan(b.camera.distance(to: b.player.pos), 20, "the camera starts where the player is")
        XCTAssertEqual([b.player.hp, b.player.maxHP, b.player.coins, b.player.damage, b.player.potions, b.player.cakes],
                       [a.player.hp, a.player.maxHP, a.player.coins, a.player.damage, a.player.potions, a.player.cakes])
        XCTAssertEqual(b.player.embers, a.player.embers)
        XCTAssertEqual(b.world.shrines.map(\.cleared), a.world.shrines.map(\.cleared))
        XCTAssertEqual(b.explored, a.explored)
        XCTAssertEqual(b.npcs.map(\.talks), a.npcs.map(\.talks))
        XCTAssertEqual(b.timeOfDay, a.timeOfDay, accuracy: 0.001)
        XCTAssertEqual(b.stats.shrines, a.stats.shrines)
        XCTAssertEqual([b.stats.ticks, b.stats.kills, b.stats.earned], [a.stats.ticks, a.stats.kills, a.stats.earned])
        XCTAssertEqual(b.world.props.count { $0.kind == .chest && !$0.active }, 1)
        XCTAssertTrue(b.pickups.contains { $0.kind == .purse(31) })
        // Saving must not wear anything down.
        XCTAssertEqual(b.save(), try XCTUnwrap(Game(saved: b.save()).map { g in g.begin(); return g.save() }))
    }

    func testAContinuedJourneyCanBeFinished() throws {
        let g = try XCTUnwrap(Game(saved: traveled().save()))
        var bot = Autopilot()
        while g.phase != .victory && g.tick < 60 * 60 * 45 { g.update(bot.input(for: g)); _ = g.drainSounds() }
        XCTAssertEqual(g.phase, .victory)
        let after = try XCTUnwrap(Game(saved: g.save()))
        XCTAssertTrue(after.lanternLit)
        XCTAssertNotNil(after.stats.king)
    }

    /// Nobody wakes in the middle of a fight, dead, or without an ember that was won.
    func testFightsStartOver() throws {
        let g = Game(seed: 3, size: smallIsland)
        g.enter(.playing)
        g.player.pos = g.world.shrines[0].center.center + Vec2(0, 30)
        for _ in 0..<120 { g.player.hp = 8; g.update(Input()) }
        XCTAssertNotNil(g.activeShrine)
        var h = try XCTUnwrap(Game(saved: g.save()))
        h.begin()
        for _ in 0..<60 { h.update(Input()) }
        XCTAssertNil(h.activeShrine)
        XCTAssertGreaterThan(h.player.pos.distance(to: h.world.shrines[0].center.center), Shrine.wallOuter)
        XCTAssertGreaterThanOrEqual(h.world.distances(from: Tile(h.player.pos))[Tile(h.villageRespawn)], 0)

        g.player.hp = 0
        g.player.coins = 12
        g.update(Input())
        XCTAssertEqual(g.phase, .dead)
        h = try XCTUnwrap(Game(saved: g.save()))
        XCTAssertEqual(h.player.hp, h.player.maxHP)
        XCTAssertEqual(h.player.pos.distance(to: h.villageRespawn), 0, accuracy: 1)
        XCTAssertTrue(h.pickups.contains { $0.kind == .purse(12) })

        let k = Game(seed: 3, size: smallIsland)
        k.enter(.playing)
        k.world.shrines[1].cleared = true
        h = try XCTUnwrap(Game(saved: k.save()))
        XCTAssertEqual(h.pickups.filter(\.isEmber).count, 1, "the ember still waits to be picked up")
        k.beginBoss()
        h = try XCTUnwrap(Game(saved: k.save()))
        XCTAssertFalse(h.bossActive || h.lanternLit)
    }

    /// The island may be another one after an update.
    func testProgressOutlivesTheIsland() throws {
        let a = traveled()
        let text = String(decoding: a.save(), as: UTF8.self).replacingOccurrences(of: "layout \(a.layout)", with: "layout 1")
        let b = try XCTUnwrap(Game(saved: Array(text.utf8)))
        XCTAssertEqual(b.player.pos, b.villageRespawn)
        XCTAssertEqual(b.player.embers, a.player.embers)
        XCTAssertEqual(b.player.coins, a.player.coins + 31)
    }

    func testDamagedSavesDoNoHarm() {
        XCTAssertNil(Game(saved: []))
        XCTAssertNil(Game(saved: Array("something else".utf8)))
        let g = Game(seed: 5, size: smallIsland)
        XCTAssertEqual(g.save(), [], "there is nothing to save on the title screen")
        g.enter(.playing)
        let good = g.save()
        var rng = RNG(seed: 12)
        for _ in 0..<150 {
            var bad = good
            for _ in 0..<4 { bad[rng.int(20..<bad.count)] = UInt8(rng.int(0..<128)) }
            if rng.chance(0.3) { bad.removeLast(rng.int(0..<bad.count)) }
            guard let h = Game(saved: bad) else { continue }
            h.begin()
            for _ in 0..<3 { h.update(Input()) }
            XCTAssertFalse(h.world.blocked(h.player.pos, half: Player.half, flying: false))
        }
        let huge = "emberwick-save 1\nseed 5\nsize 112\nat 9223372036854775807 -5\nhealth 9223372036854775807 9223372036854775807\n"
            + "belongings 9223372036854775807 -1 99 99\nstats 9223372036854775807 1 1 1 1 1 1 1 1\nlayout \(g.layout)\nexplored 9223372036854775807 9223372036854775807\n"
            + "chests -1 9223372036854775807\npurse 9223372036854775807 1 1\ntalks 9223372036854775807\n"
        XCTAssertNotNil(Game(saved: Array(huge.utf8)))
    }

    func testTheTitleAsksBeforeAJourneyIsLost() throws {
        let g = Game(seed: 5, size: smallIsland)
        g.enter(.playing)
        let saved = g.save()
        func title(_ presses: [Input]) throws -> Game {
            let t = try XCTUnwrap(Game(saved: saved))
            for _ in 0..<30 { t.update(Input()) }
            for p in presses { t.update(p); t.update(Input()) }
            return t
        }
        let down = Input(move: Vec2(0, 1)), yes = Input(held: .confirm), no = Input(held: .pause)
        XCTAssertEqual(try title([yes]).phase, .playing, "continuing is the first choice")
        XCTAssertFalse(try title([down, yes]).wantsNewGame, "it has to ask")
        XCTAssertFalse(try title([down, yes, yes]).wantsNewGame, "pressing on must not lose anything")
        XCTAssertFalse(try title([down, yes, down, no, yes]).wantsNewGame)
        let sure = try title([down, yes, down, yes])
        XCTAssertTrue(sure.wantsNewGame)
        XCTAssertEqual(sure.phase, .title)
    }

    func testItSavesEveryFewSecondsAndWhenPaused() {
        let g = Game(seed: 5, size: smallIsland)
        XCTAssertNil(g.saveIfDue())
        g.begin()
        XCTAssertNotNil(g.saveIfDue(), "a new journey replaces the old one at once")
        var saves = 0
        for _ in 0..<1500 { g.update(Input()); if g.saveIfDue() != nil { saves += 1 } }
        XCTAssertEqual(saves, 5)
        g.update(Input(held: .pause))
        XCTAssertNotNil(g.saveIfDue())
        for _ in 0..<1000 { g.update(Input()); XCTAssertNil(g.saveIfDue()) }
    }
}
