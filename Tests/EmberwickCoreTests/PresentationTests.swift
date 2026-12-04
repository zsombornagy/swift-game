import Foundation
import XCTest
@testable import EmberwickCore

final class PresentationTests: XCTestCase {
    /// Sprites are text and validated on first use, so touch them all.
    func testAllArtParses() {
        var sprites: [Sprite] = [CharacterArt.heroCast, CharacterArt.elder, CharacterArt.smith, CharacterArt.baker, CharacterArt.child,
                       MonsterArt.golem, MonsterArt.king, ItemArt.heartHalf, ItemArt.coin, ItemArt.ember,
                       ItemArt.lantern, Scenery.gate, Scenery.greatLantern, Scenery.chest,
                       Scenery.chestOpen, Scenery.sign, ShrineArt.brazier, Scenery.stump, Scenery.lamp] + Scenery.mushrooms.values.flatMap { $0 } + Array(ShrineArt.altars.values)
        for set in [MonsterArt.slime, MonsterArt.bat, MonsterArt.husk, Scenery.houses.map(\.sprite), Scenery.flowers, Scenery.clutter,
                    Scenery.ruins, Scenery.reeds, Scenery.lilies, Scenery.floes] {
            sprites += set
        }
        for s in sprites { XCTAssertTrue(s.pixels.contains { $0 != 0 }) }
        for b in Biome.allCases {
            for set in [Scenery.trees[b], Scenery.rocks[b], Scenery.bushes[b], Scenery.tallGrass[b], Scenery.litter[b]] { XCTAssertNotNil(set) }
            XCTAssertNotNil(Scenery.embers[b])
            XCTAssertNotNil(Scenery.stubble[b])
            XCTAssertEqual(Scenery.tallGrass[b]?.count, Scenery.grassSpecies * Scenery.grassDrawings)
        }
    }

    /// Whatever way they fly and however they flutter, they must fit their drawing.
    func testProjectilesFitTheirDrawings() {
        for k in 0..<64 {
            let a = Float(k) / 64 * 2 * .pi
            for s in [ProjectileArt.fireball(angle: a, age: k), ProjectileArt.darkOrb(angle: a, age: k),
                      ProjectileArt.flameWave(angle: a, age: k, strength: 1)] {
                XCTAssertGreaterThan(s.pixels.count { $0 != 0 }, 60)
                for i in 0..<s.width {
                    XCTAssertEqual([s[i, 0], s[i, s.height - 1], s[0, i], s[s.width - 1, i]], [0, 0, 0, 0], "cut off at angle \(a)")
                }
            }
        }
    }

    /// The sprite page is where people look up names, so nothing may be missing.
    func testTheCatalogNamesEveryDrawing() throws {
        let catalog = Catalog()
        XCTAssertEqual(Set(catalog.entries.map(\.name)).count, catalog.entries.count, "two drawings share a name")
        for (i, e) in catalog.entries.enumerated() {
            for look in 0..<e.looks {
                for step in stride(from: 0, to: e.steps, by: 7) {
                    let p = catalog.picture(i, look: look, step: step)
                    XCTAssertLessThanOrEqual(p.pixels.count, 400 * 400)
                    // Monsters start appearing from nothing.
                    if step > 0 || e.name != "Monster appearing" { XCTAssertTrue(p.pixels.contains { $0 != 0 }, "\(e.name) \(look) is empty") }
                }
            }
        }

        let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources/EmberwickCore/Art").standardized
        let list = try String(contentsOf: art.appendingPathComponent("Catalog.swift"), encoding: .utf8)
        // Numbers, color changes and parts that only appear inside other drawings.
        let others: Set = ["pillarRadius", "grassSpecies", "slimeTints", "emberTints", "pebbles", "recolor", "shining", "bay", "edgeRows"]
        for file in try FileManager.default.contentsOfDirectory(at: art, includingPropertiesForKeys: nil) where file.lastPathComponent != "Catalog.swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in source.split(separator: "\n") {
                let words = line.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                guard words.count > 2, words[0] == "static", words[1] == "let" || line.contains("-> Sprite") else { continue }
                let name = String(words[2])
                XCTAssertTrue(others.contains(name) || list.contains(name), "\(name) in \(file.lastPathComponent) is not in Catalog.swift")
            }
        }
    }

    func testWrapKeepsEveryWordWithinWidth() {
        let text = "Three embers pull toward three sockets. Something in the dark is holding its breath."
        let lines = Font.wrap(text, width: 120)
        XCTAssertEqual(lines.joined(separator: " "), text)
        for l in lines { XCTAssertLessThanOrEqual(Font.width(l), 120) }
    }

    func testSynthStaysInRange() {
        var synth = Synth()
        for mood in Mood.allCases {
            synth.setMood(mood)
            for s in Sound.allCases { synth.trigger(s) }
            let out = synth.render(Synth.sampleRate * 2)
            let peak = out.map(abs).max()!
            XCTAssertLessThan(peak, 1)
            XCTAssertGreaterThan(peak, 0.05, "\(mood) is silent")
        }
    }

    func testEffectsAreHeardAndVary() {
        func sound(_ s: Sound, _ times: Int = 1, after: Int = 0) -> [Float] {
            var synth = Synth()
            synth.music.stopped = true
            for _ in 0..<after { synth.trigger(s); _ = synth.render(Synth.sampleRate * 4) }
            for _ in 0..<times { synth.trigger(s) }
            return synth.render(Synth.sampleRate * 4)
        }
        for s in Sound.allCases {
            let out = sound(s), peak = out.map(abs).max()!
            XCTAssertGreaterThan(peak, 0.015, "\(s) is silent")
            XCTAssertLessThan(peak, 0.75, "\(s) is too loud")
            XCTAssertLessThan(out.suffix(400).map(abs).max()!, 0.02, "\(s) does not end")
        }
        XCTAssertNotEqual(sound(.stepSoft), sound(.stepSoft, after: 1))
        XCTAssertEqual(sound(.hit), sound(.hit, 5), "five blows at once are no louder than one")
        XCTAssertNotEqual(sound(.coin), sound(.coin, 5), "but every glimmer counts")
    }

    func testEveryLandHasItsSong() {
        let g = Game(seed: 7, size: smallIsland)
        g.enter(.playing)
        XCTAssertEqual(g.mood, .villageDay)
        g.timeOfDay = 0.8
        XCTAssertEqual(g.mood, .village)
        func stand(_ b: Biome, _ steps: Int) {
            g.player.pos = g.world.shrines.first { $0.biome == b }.map { $0.center.center + $0.gate * (Shrine.wallOuter + 24) } ?? g.villageRespawn
            for _ in 0..<steps { g.player.hp = 8; g.enemies = []; g.update(Input()) }
        }
        for (b, m) in [(Biome.autumn, Mood.autumn), (.fen, .fen), (.snow, .snow)] {
            stand(b, Game.songPatience - 10)
            XCTAssertNotEqual(g.mood, m, "it waits, in case they turn around")
            stand(b, 20)
            XCTAssertEqual(g.mood, m)
        }
        // Back and forth across a border, the song goes on.
        for _ in 0..<5 { stand(.meadow, 100); stand(.snow, 100) }
        XCTAssertEqual(g.mood, .snow)
        g.timeOfDay = 0.5
        XCTAssertEqual(g.mood, .snowDay)
    }

    /// Out in the wild a chord lasts for many seconds. It must not go on under a fight, nor stop with a click.
    func testLongNotesDieAwayWhenTheSongChanges() {
        var synth = Synth()
        synth.setMood(.autumn)
        _ = synth.render(Synth.sampleRate * 5)
        synth.music.stopped = true
        func loudness(_ out: [Float]) -> Float { out.map(abs).max()! }
        let first = synth.render(Synth.sampleRate / 10)
        XCTAssertGreaterThan(loudness(first), 0.02, "it should fade, not stop")
        _ = synth.render(Synth.sampleRate * 3)
        XCTAssertLessThan(loudness(synth.render(Synth.sampleRate / 10)), 0.001)
    }

    func testTheViewFillsTheWindow() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        for (w, h) in [(1152, 648), (1920, 1080), (2560, 1440), (1920, 947), (3024, 1890), (3456, 2234), (3440, 1440), (2880, 1800), (1153, 649)] {
            let scale = view.fit(width: w, height: h)
            XCTAssertGreaterThanOrEqual(view.layers.width * scale, w, "border at the sides of \(w)x\(h)")
            XCTAssertGreaterThanOrEqual(view.layers.height * scale, h, "border above and below \(w)x\(h)")
            view.render()
            XCTAssertEqual(view.snapshot().count, view.layers.width * view.layers.height)
        }
        // The view must not leak into the simulation.
        let small = Game(seed: 7, size: smallIsland)
        small.enter(.playing)
        for _ in 0..<200 {
            for game in [g, small] { game.update(Input(move: Vec2(1, 0.3))) }
            view.render()
        }
        XCTAssertEqual(g.player.pos, small.player.pos)
        XCTAssertEqual(g.camera, small.camera)
        XCTAssertEqual(g.rng.next(), small.rng.next())
    }

    /// Light, shadow and ground must be glued to the world. Anything glued to
    /// the screen flickers as the camera scrolls.
    func testScrollingDoesNotFlicker() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        for night in [false, true] {
            g.ambient = night ? RGB(0.24, 0.27, 0.5) : RGB(1, 1, 1)
            for (dx, dy) in [(1, 0), (0, 1), (3, 2)] {
                let start = g.camera
                view.render()
                let before = view.snapshot()
                g.camera += Vec2(Float(dx), Float(dy))
                view.render()
                let after = view.snapshot()
                var changed = 0, total = 0
                // Skip the HUD at the top, and the edges where fireflies wrap.
                for y in 70..<(Game.height - 20) {
                    for x in 20..<(Game.width - 20) {
                        total += 1
                        if after[y * Game.width + x] != before[(y + dy) * Game.width + x + dx] { changed += 1 }
                    }
                }
                g.camera = start
                let share = Double(changed) / Double(total)
                XCTAssertLessThan(share, 0.002, "night \(night), scroll \(dx),\(dy): \(share * 100)% of pixels flicker")
            }
        }
    }

    /// The camera keeps gliding for a moment after the player stops.
    func testThePlayerStandsStillOnTheGround() {
        for scale in [3, 4, 6] {
            for way in [Vec2(1, 0), Vec2(0.7, 0.7), Vec2(0, -1)] {
                let g = Game(seed: 7, size: smallIsland)
                let view = PixelRenderer(g)
                g.enter(.playing)
                for _ in 0..<37 { g.update(Input(move: way)) }
                var spots: Set<[Float]> = [], views: Set<[Float]> = []
                for _ in 0..<60 {
                    g.update(Input())
                    view.render()
                    for blend in [Float(0.3), 0.7, 1] {
                        let o = view.placement(blend: blend, scale: scale)
                        spots.insert([o.player.x - o.world.x, o.player.y - o.world.y])
                        views.insert([o.world.x - Float(view.layerOrigin.x * scale), o.world.y - Float(view.layerOrigin.y * scale)])
                    }
                }
                XCTAssertGreaterThan(views.count, 4, "the camera should still be moving")
                XCTAssertEqual(spots.count, 1, "the player shakes at scale \(scale)")
            }
        }
    }

    /// Runs, reverses, stops, swings and gets hit, watching what the display shows.
    func testCameraMovesSmoothly() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        for _ in 0..<120 { g.update(Input()) }
        g.spawn(.golem, biome: .meadow, at: g.player.pos + Vec2(26, 0))
        var views: [Vec2] = []
        for i in 0..<240 {
            let move = i < 60 ? Vec2(-1, 0) : i < 120 ? Vec2(1, 0) : i < 180 ? Vec2(0, 1) : .zero
            g.update(Input(move: move, held: i % 20 < 10 ? .attack : []))
            view.render()
            // A 120 Hz display samples every step twice.
            for blend in [Float(0.5), 1] {
                let o = view.layerOffsets(blend: blend).world
                views.append(Vec2(Float(view.layerOrigin.x) - o.x, Float(view.layerOrigin.y) - o.y))
            }
        }
        XCTAssertGreaterThan(views[0].distance(to: views[119]), 20, "the camera should follow at all")
        for i in 2..<views.count {
            let jerk = ((views[i] - views[i - 1]) - (views[i - 1] - views[i - 2])).length
            XCTAssertLessThan(jerk, 0.25, "camera lurches at sample \(i)")
        }
    }

    func testNothingBlinks() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        g.hurtPlayer(1, from: g.player.pos + Vec2(5, 0))
        for _ in 0..<80 {
            g.update(Input())
            view.render()
            XCTAssertGreaterThan(view.playerCanvas.pixels.count { $0 != 0 }, 100, "the player vanished")
        }
        // Prompts stay put for as long as they are up.
        g.enter(.dead)
        g.phaseTicks = 100
        view.render()
        let prompt = view.layers.ui
        for _ in 0..<80 {
            g.update(Input())
            view.render()
            XCTAssertEqual(view.layers.ui, prompt)
        }
    }

    /// Red closes in and the heart can be heard, until there is more than one again. It swells, and never flashes.
    func testTheLastHeartBeats() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        var red = 0
        func run(_ steps: Int) -> (beats: Int, most: Int) {
            var beats = 0, most = 0
            for _ in 0..<steps {
                g.enemies = []
                g.update(Input())
                beats += g.drainSounds().count { $0 == .heartbeat }
                view.renderInterface()
                let corner = Int(view.layers.ui.last! >> 24)
                XCTAssertLessThan(abs(corner - red), 24, "it flashed")
                red = corner
                most = max(most, corner)
            }
            return (beats, most)
        }
        g.player.hp = 3
        XCTAssertTrue(run(200) == (0, 0))
        g.player.hp = 2
        let whole = run(600)
        XCTAssertTrue((8...10).contains(whole.beats), "\(whole.beats)")
        XCTAssertTrue((100...230).contains(whole.most), "\(whole.most)")
        XCTAssertEqual(view.layers.ui[view.viewHeight / 2 * view.viewWidth + view.viewWidth / 2], 0, "the middle stays clear")
        g.player.hp = 1
        XCTAssertGreaterThan(run(600).beats, whole.beats)
        // It waits while the game does, but the red stays.
        g.enter(.paused)
        XCTAssertEqual(run(200).beats, 0)
        XCTAssertGreaterThan(red, 0)
        g.enter(.playing)
        g.player.hp = 4
        XCTAssertEqual(run(60).beats, 0)
        XCTAssertEqual(red, 0)
    }

    /// The ending is bright, but it must swell and fade. Nothing may flash.
    func testTheKingFallsWithoutFlashing() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        g.beginBoss()
        for _ in 0..<200 { g.player.hp = g.player.maxHP; g.update(Input()) }
        // Both may fall in the same step. The player wins.
        g.enemies[g.enemies.firstIndex { $0.kind == .king }!].hp = 0
        g.player.hp = 0
        g.update(Input())
        XCTAssertEqual(g.phase, .kingFalls)
        func brightness() -> Double {
            view.render()
            let sum = view.layers.back.reduce(0) { $0 + Int($1 >> 16 & 255) + Int($1 >> 8 & 255) + Int($1 & 255) }
            return Double(sum) / Double(view.layers.back.count * 3)
        }
        let watched = [0...5, 146...156, 225...282, 500...508]
        var last: Double? = brightness()
        for i in 1..<560 {
            g.update(Input())
            // Drawing is slow in debug builds, so watch only where one part hands over to the next.
            guard watched.contains(where: { $0.contains(i) }) else { last = nil; continue }
            let now = brightness()
            if let last { XCTAssertLessThan(abs(now - last), 4, "the view flashes at step \(i)") }
            last = now
        }
        XCTAssertEqual(g.phase, .victory)
        XCTAssertEqual(g.timeOfDay, 0.30, accuracy: 0.001)
        g.update(Input(held: .confirm))
        XCTAssertEqual(g.phase, .playing)
        XCTAssertEqual(g.player.hp, g.player.maxHP)
    }

    func testBendingKeepsTheRootsStill() {
        let grass = Scenery.tallGrass[.meadow]![0]
        func draw(_ bend: Float) -> [[UInt8]] {
            var c = Canvas(width: 40, height: grass.height)
            c.blit(grass, 4, 0, bend: bend)
            return (0..<c.height).map { Array(c.pixels[$0 * 40..<($0 + 1) * 40]) }
        }
        let still = draw(0), bent = draw(4.4)
        XCTAssertEqual(Array(still.suffix(5)), Array(bent.suffix(5)))
        XCTAssertNotEqual(still, bent)
    }

    /// The number is in the corner, and the iPhone app has the same one.
    func testEverythingHasTheSameVersion() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let plist = try String(contentsOf: root.appendingPathComponent("iOS/Info.plist"), encoding: .utf8)
        XCTAssertTrue(plist.contains("<key>CFBundleShortVersionString</key>\n\t<string>\(version)</string>"))
        XCTAssertTrue(version.utf8.allSatisfy { $0 == 46 || (48...57).contains($0) }, "the small letters in the corner have nothing else")
        let view = PixelRenderer(Game(seed: 7, size: smallIsland))
        view.render()
        let corner = (Game.height - 8..<Game.height).flatMap { y in (0..<20).map { view.layers.ui[y * Game.width + $0] } }
        XCTAssertGreaterThan(corner.count { $0 != 0 }, 40)
    }

    func testTheMeterShowsShortHitches() {
        var m = FrameMeter()
        for _ in 0..<60 { m.add(milliseconds: 1000 / 60) }
        XCTAssertEqual(m.current, 60)
        XCTAssertEqual(m.low, 60)
        m.add(milliseconds: 50)
        XCTAssertEqual(m.low, 20, "one slow frame is enough, and shows at once")
        for _ in 0..<60 { m.add(milliseconds: 1000 / 60) }
        XCTAssertGreaterThanOrEqual(m.current, 58, "the average hardly notices")
        XCTAssertEqual(m.low, 20, "long enough to be read")
        for _ in 0..<240 { m.add(milliseconds: 1000 / 60) }
        XCTAssertEqual(m.low, 60)
        m.add(milliseconds: 9000)
        XCTAssertEqual(m.low, 60, "the window was hidden")
    }

    /// The interface moves in whole pixels and the world does not, so anything
    /// on the interface layer that tracks the world visibly shakes.
    func testInterfaceIgnoresTheCamera() {
        let g = Game(seed: 7, size: smallIsland)
        let view = PixelRenderer(g)
        g.enter(.playing)
        g.player.pos = g.npcs[0].pos + Vec2(14, 0)
        g.camera = g.player.pos
        XCTAssertNotNil(g.interactTarget)
        view.render()
        let before = view.layers.ui
        g.camera += Vec2(3, 2)
        view.render()
        XCTAssertEqual(before, view.layers.ui)
    }

    /// The sun rises in the east, so shadows start out pointing west (left).
    func testShadowsFollowTheSun() {
        func sky(_ clock: Float) -> Sky { Sky(clock: clock, ambient: RGB(1, 1, 1), gloom: 0) }
        let day = stride(from: Float(0.30), through: 0.70, by: 0.02).map { sky($0).shadow.x }
        XCTAssertLessThan(day.first!, -1)
        XCTAssertGreaterThan(day.last!, 1)
        for (a, b) in zip(day, day.dropFirst()) { XCTAssertLessThan(a, b) }
        // Sun and moon swap places unseen: no shadow ever jumps.
        var last = sky(0)
        for k in 1...5000 {
            let now = sky(Float(k) / 5000)
            XCTAssertLessThan(abs(now.shadowStrength - last.shadowStrength), 0.02, "at \(k)")
            if abs(now.shadow.x - last.shadow.x) > 0.05 { XCTAssertLessThan(now.shadowStrength, 0.05, "at \(k)") }
            last = now
        }
    }

    func testThingsBlockLamplight() {
        func lit(_ occluders: [Occluder], x: Int) -> Float {
            var l = Lighting(width: 200, height: 100)
            l.begin(originX: 1000, originY: 1000)
            l.add(Light(pos: Vec2(1060, 1050), radius: 90, color: Light.fire), occluders: occluders)
            l.finish()
            return l.light[50 * 200 + x].x
        }
        let post = [Occluder(pos: Vec2(1090, 1050), radius: 5)]
        XCTAssertLessThan(lit(post, x: 110), lit([], x: 110) * 0.3, "behind the post")
        XCTAssertEqual(lit(post, x: 75), lit([], x: 75), "in front of it")
        XCTAssertEqual(lit(post, x: 20), lit([], x: 20), "on the other side")
    }
}
