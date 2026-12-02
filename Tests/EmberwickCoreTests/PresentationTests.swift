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
}
