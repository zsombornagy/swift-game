import XCTest
@testable import EmberwickCore

final class PresentationTests: XCTestCase {
    /// Sprites are text and validated on first use, so touch them all.
    func testAllArtParses() {
        var sprites: [Sprite] = [CharacterArt.heroCast, CharacterArt.elder, CharacterArt.smith, CharacterArt.baker, CharacterArt.child,
                       MonsterArt.golem, MonsterArt.king, ItemArt.heartHalf, ItemArt.coin, ItemArt.ember, ItemArt.bolt,
                       ItemArt.darkBolt, ItemArt.lantern, Scenery.gate, Scenery.greatLantern, Scenery.pedestal, Scenery.chest,
                       Scenery.chestOpen, Scenery.sign, Scenery.torch, Scenery.stump, Scenery.mushrooms]
        for set in [MonsterArt.slime, MonsterArt.bat, MonsterArt.husk, Scenery.houses, Scenery.walls, Scenery.flowers] {
            sprites += set
        }
        for s in sprites { XCTAssertTrue(s.pixels.contains { $0 != 0 }) }
        for b in Biome.allCases {
            for set in [Scenery.trees[b], Scenery.rocks[b], Scenery.bushes[b], Scenery.tallGrass[b]] { XCTAssertNotNil(set) }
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
        for mood in [Mood.title, .village, .wild, .battle, .boss] {
            synth.setMood(mood)
            for s in Sound.allCases { synth.trigger(s) }
            let out = synth.render(Synth.sampleRate * 2)
            let peak = out.map(abs).max()!
            XCTAssertLessThan(peak, 1)
            XCTAssertGreaterThan(peak, 0.05, "\(mood) is silent")
        }
    }

    /// Light, shadow and ground must be glued to the world. Anything glued to
    /// the screen flickers as the camera scrolls.
    func testScrollingDoesNotFlicker() {
        let g = Game(seed: 7)
        g.enter(.playing)
        for night in [false, true] {
            g.ambient = night ? RGB(0.24, 0.27, 0.5) : RGB(1, 1, 1)
            for (dx, dy) in [(1, 0), (0, 1), (3, 2)] {
                let start = g.camera
                g.render()
                let before = g.snapshot()
                g.camera += Vec2(Float(dx), Float(dy))
                g.render()
                let after = g.snapshot()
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

    /// Runs, reverses, stops, swings and gets hit, watching what the display shows.
    func testCameraMovesSmoothly() {
        let g = Game(seed: 7)
        g.enter(.playing)
        for _ in 0..<120 { g.update(Input()) }
        g.spawn(.golem, biome: .meadow, at: g.player.pos + Vec2(26, 0))
        var views: [Vec2] = []
        for i in 0..<240 {
            let move = i < 60 ? Vec2(-1, 0) : i < 120 ? Vec2(1, 0) : i < 180 ? Vec2(0, 1) : .zero
            g.update(Input(move: move, held: i % 20 < 10 ? .attack : []))
            g.render()
            // A 120 Hz display samples every step twice.
            for blend in [Float(0.5), 1] {
                let o = g.layerOffsets(blend: blend).world
                views.append(Vec2(Float(g.layerOrigin.x) - o.x, Float(g.layerOrigin.y) - o.y))
            }
        }
        XCTAssertGreaterThan(views[0].distance(to: views[119]), 20, "the camera should follow at all")
        for i in 2..<views.count {
            let jerk = ((views[i] - views[i - 1]) - (views[i - 1] - views[i - 2])).length
            XCTAssertLessThan(jerk, 0.25, "camera lurches at sample \(i)")
        }
    }

    func testBendingKeepsTheRootsStill() {
        let grass = Scenery.tallGrass[.meadow]![0]
        func draw(_ bend: Float) -> [[UInt8]] {
            var c = Canvas(width: 24, height: grass.height)
            c.blit(grass, 4, 0, bend: bend)
            return (0..<c.height).map { Array(c.pixels[$0 * 24..<($0 + 1) * 24]) }
        }
        let still = draw(0), bent = draw(2)
        XCTAssertEqual(Array(still.suffix(5)), Array(bent.suffix(5)))
        XCTAssertNotEqual(still[2], bent[2])
    }

    /// The interface moves in whole pixels and the world does not, so anything
    /// on the interface layer that tracks the world visibly shakes.
    func testInterfaceIgnoresTheCamera() {
        let g = Game(seed: 7)
        g.enter(.playing)
        g.player.pos = g.npcs[0].pos + Vec2(14, 0)
        g.camera = g.player.pos
        XCTAssertNotNil(g.interactTarget)
        g.render()
        let before = g.layers.ui
        g.camera += Vec2(3, 2)
        g.render()
        XCTAssertEqual(before, g.layers.ui)
    }
}
