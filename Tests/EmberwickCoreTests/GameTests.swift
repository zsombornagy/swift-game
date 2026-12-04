import XCTest
@testable import EmberwickCore

final class GameTests: XCTestCase {
    private func started(seed: UInt64 = 7) -> Game {
        let g = Game(seed: seed, size: smallIsland)
        g.enter(.playing)
        return g
    }

    /// The headline test: a bot using ordinary input finishes the whole game.
    func testAutopilotWinsTheGame() {
        for seed in UInt64(1)...4 {
            let g = Game(seed: seed, size: smallIsland)
            var bot = Autopilot()
            let limit = 60 * 60 * 45
            while g.phase != .victory && g.tick < limit { g.update(bot.input(for: g)); _ = g.drainSounds() }
            XCTAssertEqual(g.phase, .victory, "seed \(seed): embers \(g.player.embers), deaths \(g.stats.deaths), at \(Tile(g.player.pos))")
        }
    }

    func testAutopilotWinsOnAFullSizeIsland() {
        let g = Game(seed: 7)
        var bot = Autopilot()
        while g.phase != .victory && g.tick < 60 * 60 * 90 { g.update(bot.input(for: g)); _ = g.drainSounds() }
        XCTAssertEqual(g.phase, .victory, "embers \(g.player.embers), deaths \(g.stats.deaths), at \(Tile(g.player.pos))")
        // Along the way it kept track.
        XCTAssertEqual(g.stats.shrines.count, 3)
        for t in g.stats.shrines.values { XCTAssertTrue(t > 0 && t < g.stats.king ?? 0) }
        XCTAssertGreaterThan(g.stats.earned, g.player.coins)
        XCTAssertEqual(Interface.time(60 * 65), "1:05")
        XCTAssertEqual(Interface.time(60 * (3600 + 2 * 60 + 9)), "1:02:09")
    }

    /// It goes from tile to tile, so a person can die in places that it finds no way to.
    func testAutopilotGivesUpOnMoneyOutOfReach() {
        let g = started(seed: 2)
        g.pickups.append(Pickup(kind: .purse(50), pos: Tile(2, 2).center, vel: .zero))
        var bot = Autopilot()
        while g.phase != .victory && g.tick < 60 * 60 * 45 { g.update(bot.input(for: g)); _ = g.drainSounds() }
        XCTAssertEqual(g.phase, .victory)
    }

    /// What the smith asks must not grow as fast as the island, or the sword comes too late to help.
    func testTheSwordStaysAffordable() {
        let small = started(), large = Game(seed: 7)
        XCTAssertEqual(small.whetstonePrice, 40)
        XCTAssertTrue((80...130).contains(large.whetstonePrice), "\(large.whetstonePrice)")
        XCTAssertLessThan(large.potionPrice * 3, large.whetstonePrice)
    }

    /// The island and everything on it are the same, or a save would not fit any more. Only monsters are added.
    func testDifficultyLeavesTheIslandAlone() {
        for size in [smallIsland, World.standardSize] {
            let normal = Game(seed: 7, size: size)
            for d in [Difficulty.hard, .nightmare] {
                let g = Game(seed: 7, size: size, difficulty: d), n = normal.world.spawns.count
                XCTAssertEqual(g.layout, normal.layout)
                XCTAssertEqual(g.world.propAt, normal.world.propAt)
                XCTAssertEqual(g.world.spawns.prefix(n).map(\.tile), normal.world.spawns.map(\.tile))
                XCTAssertGreaterThan(g.world.spawns.count, n)
                let steps = g.world.distances(from: Tile(g.player.pos))
                for s in g.world.spawns.dropFirst(n) {
                    XCTAssertGreaterThan(steps[s.tile], 0)
                    XCTAssertGreaterThan(s.tile.distance(to: g.world.village), 16)
                }
            }
        }
    }

    func testHarderMeansLessTimeAndMoreHarm() {
        func cost(_ d: Difficulty, embers: Bool) -> Int {
            let g = Game(seed: 7, size: smallIsland, difficulty: d)
            g.enter(.playing)
            if embers { g.player.embers = [.autumn] }
            g.activeShrine = 0
            let before = g.player.hp
            g.hurtPlayer(1, from: g.player.pos + Vec2(5, 0))
            return before - g.player.hp
        }
        XCTAssertEqual(Difficulty.allCases.map { cost($0, embers: false) }, [1, 1, 1], "the first shrine is hard enough")
        XCTAssertEqual(Difficulty.allCases.map { cost($0, embers: true) }, [1, 1, 2])
        for n in [18, 26, 30, 44] {
            XCTAssertEqual(Difficulty.normal.hurried(n), n)
            XCTAssertLessThan(Difficulty.hard.hurried(n), n)
            XCTAssertLessThan(Difficulty.nightmare.hurried(n), Difficulty.hard.hurried(n))
            // About as long as a person needs to react.
            XCTAssertGreaterThan(Difficulty.nightmare.hurried(n), 12)
        }
    }

    func testTheBotWinsHarderJourneysToo() {
        for d in [Difficulty.hard, .nightmare] {
            let g = Game(seed: 2, size: smallIsland, difficulty: d)
            var bot = Autopilot()
            while g.phase != .victory && g.tick < 60 * 60 * 60 { g.update(bot.input(for: g)); _ = g.drainSounds() }
            XCTAssertEqual(g.phase, .victory, "\(d): deaths \(g.stats.deaths)")
        }
    }

    /// Whatever lies where it has not been must not make a difference to where it goes.
    func testAutopilotKnowsOnlyWhatItHasSeen() {
        let g = Game(seed: 5, size: smallIsland)
        var bot = Autopilot(), compared = 0
        while g.stats.shrines.count < 2 && g.tick < 60 * 60 * 20 {
            g.update(bot.input(for: g))
            _ = g.drainSounds()
            guard g.phase == .playing, g.tick % 97 == 0 else { continue }
            // Without memories, so that it has to make up its mind again.
            var a = Autopilot(), b = Autopilot()
            let before = a.input(for: g), world = g.world
            world.ground.forEachTile { t in
                guard !g.explored[t] else { return }
                g.world.ground[t] = .water
                g.world.propAt[t] = -1
            }
            let after = b.input(for: g)
            g.world = world
            XCTAssertEqual(before.move, after.move, "step \(g.tick)")
            XCTAssertEqual(before.held, after.held, "step \(g.tick)")
            compared += 1
        }
        XCTAssertEqual(g.stats.shrines.count, 2)
        XCTAssertGreaterThan(compared, 50)
    }

    func testAutopilotOpensChestsOnItsWay() {
        let g = Game(seed: 7)
        var bot = Autopilot()
        while g.stats.chests == 0 && g.tick < 60 * 60 * 20 { g.update(bot.input(for: g)); _ = g.drainSounds() }
        XCTAssertGreaterThan(g.stats.chests, 0)
    }

    /// It stands for a person, who does not react the moment a monster shows up.
    func testAutopilotTakesAMomentToNotice() {
        let g = started()
        var bot = Autopilot()
        let i = g.spawn(.slime, biome: .meadow, at: g.player.pos + Vec2(16, 0))
        g.enemies[i].state = .idle
        var drew: Int?
        for step in 0..<Autopilot.noticing.upperBound + 10 where drew == nil {
            // It only stands there, so nothing but looking gives it away.
            g.tick += 1
            if bot.input(for: g).held.contains(.attack) { drew = step }
        }
        XCTAssertGreaterThanOrEqual(drew ?? 0, Autopilot.noticing.lowerBound)
        XCTAssertNotNil(drew, "it never noticed")
    }

    func testReplayIsDeterministic() {
        func run(rendering: Bool) -> (Vec2, Int, Int, UInt64) {
            let g = Game(seed: 11, size: smallIsland)
            let view = PixelRenderer(g)
            var bot = Autopilot()
            for _ in 0..<4000 {
                g.update(bot.input(for: g))
                if rendering && g.tick % 50 == 0 { view.render() }
            }
            return (g.player.pos, g.stats.kills, g.player.coins, g.rng.next())
        }
        let a = run(rendering: false), b = run(rendering: true)
        XCTAssertEqual(a.0, b.0)
        XCTAssertEqual(a.1, b.1)
        XCTAssertEqual(a.2, b.2)
        XCTAssertEqual(a.3, b.3, "rendering must not consume game randomness")
    }

    func testOneSwingHitsOnce() {
        let g = started()
        g.player.aim = Vec2(1, 0)
        let i = g.spawn(.golem, biome: .snow, at: g.player.pos + Vec2(20, 0))
        g.update(Input(held: .attack))
        for _ in 0..<30 { g.update(Input()) }
        XCTAssertEqual(g.enemies[i].hp, EnemyKind.golem.maxHP - 1)
    }

    func testFlameWaveAndItsSwingHitOnce() {
        for (distance, sharp) in [(Float(16), 1), (20, 1), (26, 1), (32, 1), (16, 2), (26, 2)] {
            let g = started()
            g.player.damage = sharp
            g.player.aim = Vec2(1, 0)
            g.player.embers = [.autumn]
            let i = g.spawn(.golem, biome: .snow, at: g.player.pos + Vec2(distance, 0))
            g.update(Input(held: .attack))
            for _ in 0..<40 { g.update(Input()) }
            XCTAssertEqual(g.enemies[i].hp, EnemyKind.golem.maxHP - sharp, "at \(distance)")
        }
    }

    /// Held long enough and let go, the sword strikes everyone around, once and three times as hard.
    func testHoldingTheSwordBackEndsInASpin() {
        func hold(_ steps: Int, _ meanwhile: (Game, Int) -> Void = { _, _ in }) -> [Int] {
            let g = started()
            g.player.aim = Vec2(1, 0)
            for k in 0..<steps { g.update(Input(held: .attack)); meanwhile(g, k) }
            g.enemies = []
            for k in 0..<4 { g.spawn(.golem, biome: .snow, at: g.player.pos + Vec2(angle: Float(k) * .pi / 2, length: 30)) }
            let ids = g.enemies.map { $0.id }
            for _ in 0..<(Player.spinFrames + 4) { g.update(Input()) }
            return g.enemies.filter { ids.contains($0.id) }.map { $0.hp }
        }
        let long = Player.swingFrames + Player.chargeFrames + 2, whole = EnemyKind.golem.maxHP
        XCTAssertEqual(hold(long), [Int](repeating: whole - 3, count: 4))
        XCTAssertEqual(hold(long * 4), [Int](repeating: whole - 3, count: 4), "it waits to be let go")
        XCTAssertEqual(hold(long - 8), [Int](repeating: whole, count: 4), "too short")
        // A blow loses it, and so does a look at the map.
        let hurt = hold(long) { g, k in if k == long - 3 { g.hurtPlayer(1, from: g.player.pos + Vec2(5, 0)) } }
        XCTAssertEqual(hurt, [Int](repeating: whole, count: 4))
        let g = started()
        for _ in 0..<long { g.update(Input(held: .attack)) }
        XCTAssertTrue(g.player.charged)
        g.update(Input(held: [.attack, .map]))
        for _ in 0..<3 { g.update(Input()) }
        g.update(Input(held: .map))
        g.update(Input())
        XCTAssertEqual(g.phase, .playing)
        XCTAssertEqual(g.player.swing, 0)
        // A roll keeps it.
        for _ in 0..<(long + 1) { g.update(Input(held: .attack)) }
        g.update(Input(move: Vec2(0, 1), held: [.attack, .roll]))
        for _ in 0..<(Player.rollFrames + 2) { g.update(Input()) }
        XCTAssertTrue(g.player.spinning)
    }

    /// The blade must not jump from where it was held back to where the spin begins, nor at the end of it.
    func testTheBladeNeverJumps() {
        let g = started()
        var last: Float?
        for k in 0..<110 {
            g.update(Input(held: k < 70 ? .attack : []))
            guard g.player.swing > 0 || g.player.charge > 0 else { last = nil; continue }
            let a = g.player.swing > 0 ? g.swingAngle : g.restAngle
            if let last { XCTAssertLessThan(abs(angleDelta(a, last)), 0.75, "at \(k)") }
            last = a
        }
    }

    /// Waiting for a bolt sends it back. A blade that is already on its way only swats it.
    func testBoltsFlyBackToWhoeverThrewThem() {
        func meet(at distance: Float, first: Int) -> (g: Game, husk: Int) {
            let g = started()
            g.player.aim = Vec2(1, 0)
            let i = g.spawn(.husk, biome: .meadow, at: g.player.pos + Vec2(90, 0))
            g.enemies[i].cooldown = 500
            for _ in 0..<first { g.update(Input(held: .attack)) }
            g.projectiles.append(Projectile(kind: .ember, pos: g.player.body + Vec2(distance, 0), vel: Vec2(-2, 0), life: 120, from: g.enemies[i].id))
            return (g, i)
        }
        let (g, i) = meet(at: 24, first: 0)
        g.update(Input(held: .attack))
        for _ in 0..<6 { g.update(Input()) }
        XCTAssertEqual(g.projectiles.map { $0.kind }, [.returned])
        for _ in 0..<60 { g.update(Input()) }
        XCTAssertEqual(g.enemies[i].hp, EnemyKind.husk.maxHP - 3)
        XCTAssertEqual(g.player.hp, g.player.maxHP)
        let late = meet(at: 24, first: 10).g
        for _ in 0..<3 { late.update(Input()) }
        XCTAssertTrue(late.projectiles.isEmpty)
        // Whoever threw it may be gone.
        let gone = meet(at: 24, first: 0).g
        gone.enemies = []
        gone.update(Input(held: .attack))
        for _ in 0..<200 { gone.update(Input()) }
        XCTAssertTrue(gone.projectiles.isEmpty)
    }

    /// Whoever stands there is hit once. Whoever rolls at the right moment is not, and finds the golem dazed.
    func testARollGoesThroughTheRingOfIce() {
        func slam(_ b: Biome, rolls: Bool) -> Game {
            let g = started()
            let i = g.spawn(.golem, biome: b, at: g.player.pos + Vec2(44, 0))
            g.enemies[i].cooldown = 0
            var rolled = false
            for _ in 0..<(Game.slamWindup + 60) {
                let close = g.hazards.contains { abs(g.player.pos.distance(to: $0.pos) - $0.radius) < 11 }
                g.enemies = g.enemies.filter { $0.kind == .golem }
                g.update(Input(held: rolls && close && !rolled ? .roll : []))
                if close { rolled = true }
                if g.hazards.isEmpty, rolled { break }
            }
            return g
        }
        let hit = slam(.snow, rolls: false), missed = slam(.snow, rolls: true)
        XCTAssertEqual(hit.player.hp, hit.player.maxHP - 1)
        XCTAssertEqual(missed.player.hp, missed.player.maxHP)
        XCTAssertEqual(missed.enemies.first?.state, .recovering)
        let elsewhere = started()
        let i = elsewhere.spawn(.golem, biome: .autumn, at: elsewhere.player.pos + Vec2(44, 0))
        elsewhere.enemies[i].cooldown = 0
        for _ in 0..<80 { elsewhere.update(Input()); XCTAssertTrue(elsewhere.hazards.isEmpty) }
    }

    func testEmbersBurnWhoStandsInThemAndASwingPutsThemOut() {
        let g = started()
        g.hazards = [.embers(g.player.pos)]
        for _ in 0..<20 { g.enemies = []; g.update(Input()) }
        XCTAssertEqual(g.player.hp, g.player.maxHP, "no warning")
        for _ in 0..<10 { g.enemies = []; g.update(Input()) }
        XCTAssertEqual(g.player.hp, g.player.maxHP - 1)
        g.hazards = [.embers(g.player.pos + g.player.aim * 20)]
        let hp = g.player.hp
        for k in 0..<60 { g.enemies = []; g.update(Input(held: k == 0 ? .attack : [])) }
        XCTAssertTrue(g.hazards.isEmpty)
        XCTAssertEqual(g.player.hp, hp)
    }

    func testOnlySlimesOfTheCinderwoodLeaveEmbers() {
        for b in Biome.allCases {
            let g = started()
            g.invincible = true
            g.spawn(.slime, biome: b, at: g.player.pos + Vec2(60, 0))
            var burned = false
            for _ in 0..<300 {
                g.enemies = g.enemies.filter { $0.kind == .slime && $0.biome == b }
                g.update(Input())
                burned = burned || g.hazards.contains { $0.kind == .embers }
            }
            XCTAssertEqual(burned, b == .autumn, "\(b)")
        }
    }

    func testABigSlimeFallsApartAndASpinCatchesBothHalves() {
        func strike(charged: Bool) -> Game {
            let g = started()
            g.invincible = true
            g.enemies = []
            let i = g.spawn(.slime, biome: .fen, at: g.player.pos + Vec2(20, 0))
            g.enemies[i].grow()
            g.enemies[i].hp = 1
            g.enemies[i].timer = 100
            g.player.charge = charged ? Player.chargeFrames : 0
            // Letting go of a full charge swings. Otherwise it takes a press.
            for k in 0..<30 { g.update(Input(move: k == 0 ? Vec2(1, 0) : .zero, held: !charged && k == 0 ? .attack : [])) }
            return g
        }
        let cut = strike(charged: false).enemies.filter { $0.biome == .fen }
        XCTAssertEqual(cut.count, 2)
        XCTAssertTrue(cut.allSatisfy { !$0.big && $0.hp == 2 })
        XCTAssertTrue(strike(charged: true).enemies.filter { $0.biome == .fen }.isEmpty)
    }

    /// Fire, thorns and frost, in this order, and each of them is used soon.
    func testTheKingBorrowsThePowersOfTheShrines() {
        let g = started()
        g.player.pos = g.world.village.center + Vec2(0, 40)
        g.beginBoss()
        g.invincible = true
        func king() -> Int { g.enemies.firstIndex { $0.kind == .king }! }
        for _ in 0..<400 { g.update(Input()) }
        XCTAssertNil(g.enemies[king()].power)
        XCTAssertTrue(g.hazards.isEmpty)
        for (hp, power, kind) in [(130, Biome.autumn, Hazard.Kind.embers), (80, .fen, .thorns), (40, .snow, .frost)] {
            g.enemies[king()].hp = hp
            g.update(Input())
            XCTAssertEqual(g.enemies[king()].power, power)
            XCTAssertEqual(g.enemies[king()].state, .recovering)
            var used = false
            for _ in 0..<260 {
                g.update(Input())
                used = used || g.hazards.contains { $0.kind == kind }
            }
            XCTAssertTrue(used, "\(power)")
        }
        g.enemies[king()].hp = 0
        g.update(Input())
        XCTAssertEqual(g.fallenKing.power, .snow)
        XCTAssertTrue(g.hazards.isEmpty)
    }

    func testADazedGolemTakesTwiceTheDamage() {
        let g = started()
        g.player.aim = Vec2(1, 0)
        let i = g.spawn(.golem, biome: .snow, at: g.player.pos + Vec2(20, 0))
        g.enemies[i].state = .recovering
        g.enemies[i].timer = 75
        g.update(Input(held: .attack))
        for _ in 0..<30 { g.update(Input()) }
        XCTAssertEqual(g.enemies[i].hp, EnemyKind.golem.maxHP - 2)
    }

    /// However many blows land, most of every second has to move, and coins never stop.
    func testHitsInACrowdDoNotFreezeTheGame() {
        let g = started()
        let coin = Pickup(kind: .coin, pos: g.player.pos + Vec2(80, 0), vel: Vec2(0.5, 0))
        g.pickups.append(coin)
        var still = 0
        for step in 0..<60 {
            if g.hitStop > 0 { still += 1 }
            let i = g.spawn(.slime, biome: .meadow, at: g.player.pos + Vec2(60, 0))
            g.hurt(enemy: i, damage: 99, from: g.player.body, swing: step)
            let age = g.pickups.first?.age
            g.update(Input())
            XCTAssertEqual(g.pickups.first?.age, age.map { $0 + 1 })
        }
        XCTAssertGreaterThan(still, 4, "a blow should still be felt")
        XCTAssertLessThan(still, 16)
    }

    /// The elder's flasks come when she says so, and not before. They must not get lost if the game ends while she talks.
    func testTheElderHandsOverHerPotionsOnTheLastPage() throws {
        let g = started()
        g.talk(to: 0)
        while let d = g.dialogue, d.page < d.pages.count - 1 {
            XCTAssertEqual(g.player.potions, 0)
            XCTAssertEqual(try XCTUnwrap(Game(saved: g.save())).player.potions, 2)
            g.update(Input(held: .interact))
            g.update(Input())
        }
        XCTAssertEqual(g.phase, .dialogue)
        XCTAssertEqual(g.player.potions, 2)
        XCTAssertEqual(g.giftsInFlight, 2)
        XCTAssertEqual(try XCTUnwrap(Game(saved: g.save())).player.potions, 2)
        for _ in 0..<(Game.heartLanding + 2) { g.update(Input()) }
        XCTAssertEqual(g.giftsInFlight, 1, "they land one after the other")
        for _ in 0..<Game.giftGap { g.update(Input()) }
        XCTAssertEqual(g.giftsInFlight, 0)
    }

    func testRollAvoidsDamage() {
        let g = started()
        g.update(Input(move: Vec2(0, 1), held: .roll))
        let hp = g.player.hp
        g.hurtPlayer(2, from: g.player.pos)
        XCTAssertEqual(g.player.hp, hp)
        for _ in 0..<40 { g.update(Input()) }
        g.hurtPlayer(2, from: g.player.pos + Vec2(5, 0))
        XCTAssertEqual(g.player.hp, hp - 2)
    }

    func testDeathReturnsPlayerHomeAndReopensShrine() {
        let g = started()
        g.player.pos = g.world.shrines[0].center.center + Vec2(0, 30)
        g.update(Input())
        XCTAssertEqual(g.activeShrine, 0)
        XCTAssertTrue(g.world.props[g.world.shrines[0].gates[0]].active)
        g.player.hp = 0
        g.update(Input())
        XCTAssertEqual(g.phase, .dead)
        for _ in 0..<80 { g.update(Input()) }
        g.update(Input(held: .confirm))
        XCTAssertEqual(g.phase, .playing)
        XCTAssertEqual(g.player.hp, g.player.maxHP)
        XCTAssertNil(g.activeShrine)
        XCTAssertFalse(g.world.props[g.world.shrines[0].gates[0]].active)
        XCTAssertLessThan(g.player.pos.distance(to: g.world.village.center), 48)
    }

    func testTheMoneyOfTheFallenWaitsForThem() {
        let g = started()
        let first = g.world.shrines[0].center.center + g.world.shrines[0].gate * 150
        func die(at p: Vec2) {
            g.player.pos = p
            g.enemies.removeAll()
            g.player.hp = 0
            g.update(Input())
            XCTAssertEqual(g.phase, .dead)
            XCTAssertEqual(g.player.coins, 0)
            for _ in 0..<80 { g.update(Input()) }
            g.update(Input(held: .confirm))
            XCTAssertEqual(g.phase, .playing)
        }
        g.player.coins = 70
        die(at: first)
        g.invincible = true
        // Longer than anything else stays on the ground.
        for _ in 0..<(Pickup.lifetime + 100) { g.update(Input()) }
        // A second death neither loses it nor leaves an empty purse.
        die(at: g.villageRespawn)
        XCTAssertEqual(g.pickups.count { $0.kind == .purse(70) }, 1)
        XCTAssertEqual(g.pickups.count { $0.lasts }, 1)
        g.player.pos = first
        for _ in 0..<40 { g.update(Input()) }
        XCTAssertGreaterThanOrEqual(g.player.coins, 70)
        XCTAssertFalse(g.pickups.contains { $0.lasts })
    }

    func testPotionsHealUnlessInterrupted() {
        let g = started()
        g.player.hp = 1
        g.update(Input(held: .drink))
        XCTAssertEqual(g.player.drinking, 0, "there is nothing to drink")
        g.player.potions = 2
        g.update(Input())
        g.update(Input(held: .drink))
        for _ in 0..<(Player.drinkFrames - 5) { g.update(Input()) }
        XCTAssertEqual(g.player.hp, 1)
        for _ in 0..<10 { g.update(Input()) }
        XCTAssertEqual(g.player.hp, 1 + Game.potionStrength)
        XCTAssertEqual(g.player.potions, 1)
        g.player.hp = 4
        g.update(Input(held: .drink))
        g.hurtPlayer(1, from: g.player.pos + Vec2(5, 0))
        for _ in 0..<60 { g.update(Input()) }
        XCTAssertEqual(g.player.hp, 3)
        XCTAssertEqual(g.player.potions, 1, "a spoiled drink costs nothing")
    }

    func testTheTraderSellsAsManyAsTheBeltHolds() {
        let g = started()
        let trader = g.npcs.first { $0.role == .trader }!
        g.player.pos = trader.pos + Vec2(0, 14)
        g.player.coins = g.potionPrice * 9 + 1
        for k in 0..<2000 { g.enemies.removeAll(); g.update(Input(held: k % 2 == 0 ? .interact : [])) }
        XCTAssertEqual(g.player.potions, Player.potionLimit)
        XCTAssertEqual(g.player.coins, g.potionPrice * 4 + 1)
    }

    func testMonstersDropNoHearts() {
        let g = started()
        g.player.hp = 1
        g.invincible = true
        for _ in 0..<200 {
            let e = g.spawn(.slime, biome: .meadow, at: g.player.pos + Vec2(60, 0))
            g.enemies[e].hp = 0
            g.update(Input())
        }
        XCTAssertFalse(g.pickups.contains { $0.kind == .heart })
    }

    func testANewHeartIsAnnouncedAfterTheDialogue() {
        let g = started()
        g.player.coins = 25
        g.player.hp = 1
        g.say("Bryn", ["Buy?"], offer: .heartCake)
        for _ in 0..<10 { g.update(Input()) }
        g.update(Input(held: .interact))
        XCTAssertEqual(g.player.maxHP, 10)
        XCTAssertEqual(g.player.hp, 10)
        XCTAssertNotEqual(g.banner.text, "+1 heart")
        // One press shows the whole page, the next closes it.
        for held in [Buttons.interact, [], .interact] { g.update(Input()); g.update(Input(held: held)) }
        XCTAssertEqual(g.phase, .playing)
        XCTAssertEqual(g.banner.text, "+1 heart")
        // The banner waits for the heart to land.
        XCTAssertLessThan(g.banner.age, 0)
    }

    func testChestsShowWhatTheyGive() {
        let g = started()
        for chest in g.world.props.filter({ $0.kind == .chest && $0.variant == 0 }) {
            let middle = chest.tile.center, before = g.player.coins
            g.player.pos = middle + Vec2(0, 14)
            g.update(Input())
            g.update(Input(held: .interact))
            XCTAssertGreaterThan(g.pickups.count, 5)
            for _ in 0..<40 { g.enemies.removeAll(); g.update(Input()) }
            XCTAssertEqual(g.player.coins, before, "they must be seen before they are collected")
            for p in g.pickups { XCTAssertGreaterThan(p.pos.distance(to: middle), 8, "stuck inside the chest") }
            for _ in 0..<120 { g.enemies.removeAll(); g.update(Input()) }
            XCTAssertGreaterThanOrEqual(g.player.coins, before + 5)
        }
    }

    func testTheMapShowsOnlyWhatWasSeen() {
        let g = started()
        func seen() -> Int { g.explored.cells.count { $0 } }
        let start = seen()
        XCTAssertTrue(g.explored[g.world.village])
        XCTAssertLessThan(start, g.explored.cells.count / 5)
        for s in g.world.shrines { XCTAssertFalse(g.found(s)) }
        let view = PixelRenderer(g)
        view.render()
        g.enter(.map)
        view.render()
        XCTAssertEqual(seen(), start, "looking at the map must not uncover it")
        g.enter(.playing)
        let shrine = g.world.shrines[0]
        g.player.pos = shrine.center.center + shrine.gate * 140
        g.update(Input())
        XCTAssertTrue(g.found(shrine))
        XCTAssertTrue(g.explored[g.world.village], "what was seen stays on the map")
        XCTAssertEqual(g.world.shrines.count { g.found($0) }, 1)
    }

    /// Every cheat must work from every state, in any order.
    func testCheatsLeaveAPlayableGame() {
        let g = Game(seed: 3, size: smallIsland)
        for first in Cheat.allCases {
            for second in Cheat.allCases {
                for c in [first, second] {
                    g.cheat(c)
                    for _ in 0..<8 { g.update(Input()); _ = g.drainSounds() }
                }
                XCTAssertFalse(g.world.blocked(g.player.pos, half: Player.half, flying: false), "\(first), \(second): stuck in something")
                XCTAssertEqual(g.player.maxHP, 8 + 2 * g.player.embers.count, "\(first), \(second)")
                XCTAssertEqual(g.bossActive, g.bossNight, "\(first), \(second)")
            }
        }
        g.cheat(.boss)
        XCTAssertEqual(g.phase, .playing)
        XCTAssertEqual(g.enemies.count { $0.kind == .king }, 1)
        g.cheat(.ending)
        for _ in 0..<(Game.sunLands + 5) { g.update(Input()) }
        XCTAssertEqual(g.phase, .victory)
        // A shrine can be fought again, with closed gates and all.
        g.cheat(.mirefen)
        XCTAssertNil(g.activeShrine)
        g.player.pos = g.world.shrines.first { $0.biome == .fen }!.center.center + Vec2(0, 20)
        g.update(Input())
        XCTAssertNotNil(g.activeShrine)
    }

    func testShopRefusesThePoorAndChargesTheRich() {
        for (coins, damage, left) in [(0, 1, 0), (45, 2, 5)] {
            let g = started()
            g.player.coins = coins
            g.say("Toll", ["Buy?"], offer: .whetstone)
            for _ in 0..<10 { g.update(Input()) }
            g.update(Input(held: .interact))
            XCTAssertEqual(g.player.damage, damage)
            XCTAssertEqual(g.player.coins, left)
        }
    }
}
