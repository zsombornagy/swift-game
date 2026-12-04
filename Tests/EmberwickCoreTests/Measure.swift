import Foundation
import XCTest
@testable import EmberwickCore

/// Not a test. It lets the bot play many islands on every difficulty and prints how that went, to tune the game by:
///
///     MEASURE=1 swift test -Xswiftc -O --filter Measure
final class Measure: XCTestCase {
    private struct Result: Sendable { var won = false, minutes = 0, deaths = 0, toKing = 0, hurt = 0, byKing = 0, potions = 0, end = "" }

    private static func play(_ seed: UInt64, _ size: Int, _ d: Difficulty) -> Result {
        let g = Game(seed: seed, size: size, difficulty: d)
        var bot = Autopilot(), r = Result()
        // Whoever dies that often does not get anywhere any more.
        while g.phase != .victory && g.tick < 60 * 60 * 90 && g.stats.deaths < 40 {
            let boss = g.bossActive, hurt = g.stats.damageTaken, deaths = g.stats.deaths
            g.update(bot.input(for: g))
            _ = g.drainSounds()
            if boss { r.byKing += g.stats.damageTaken - hurt; r.toKing += g.stats.deaths - deaths }
        }
        (r.won, r.minutes, r.deaths) = (g.phase == .victory, g.tick / 3600, g.stats.deaths)
        (r.hurt, r.potions) = (g.stats.damageTaken, g.stats.potions)
        r.end = "seed \(seed): \(r.minutes) min, \(r.deaths) deaths, \(g.player.embers.count) embers, at \(Tile(g.player.pos))"
        return r
    }

    func testMeasure() throws {
        guard ProcessInfo.processInfo.environment["MEASURE"] != nil else { throw XCTSkip("only when asked for") }
        for (size, count) in [(smallIsland, 24), (World.standardSize, 24)] {
            for d in Difficulty.allCases {
                let results = Results()
                DispatchQueue.concurrentPerform(iterations: count) { k in results.add(Self.play(UInt64(k + 1), size, d)) }
                let all = results.all, n = Float(count)
                func mean(_ f: (Result) -> Int) -> String { String(format: "%.1f", Float(all.reduce(0) { $0 + f($1) }) / n) }
                func middle(_ f: (Result) -> Int) -> Int { all.map(f).sorted()[count / 2] }
                print("MEASURE \(size) \(d.label): won \(all.count { $0.won }) of \(count), minutes \(middle(\.minutes)), deaths \(middle(\.deaths)) (mean \(mean(\.deaths)), to the king \(mean(\.toKing))),",
                      "half hearts lost \(mean(\.hurt)), to the king \(mean(\.byKing)), potions \(mean(\.potions))")
                for r in all where !r.won { print("MEASURE   lost \(r.end)") }
            }
        }
    }

    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var all: [Result] = []
        func add(_ r: Result) { lock.withLock { all.append(r) } }
    }
}
