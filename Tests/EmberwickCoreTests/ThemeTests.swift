import Foundation
import XCTest
@testable import EmberwickCore

/// These never set `Theme.current`: the drawings are made once, and every other test uses them.
final class ThemeTests: XCTestCase {
    private func theme(_ text: String) -> Theme { Theme(Array(text.utf8)) }

    /// The template is what people start from, so reading it back has to give the same game.
    func testTheTemplateIsTheGameItself() {
        let t = Theme(Theme.template())
        XCTAssertEqual(t.problems, [])
        XCTAssertEqual(t.colors.count, Pal.count - 1)
        for (i, rgb) in t.colors { XCTAssertEqual(rgb, Pal.originalRGB[Int(i)]) }
        XCTAssertGreaterThan(Theme.originals.count, 200)
        XCTAssertEqual(t.sprites.count, Theme.originals.count, "two drawings share a name")
        for (name, s) in Theme.originals { XCTAssertEqual(t.sprites[name]?.pixels, s.pixels, name) }
        for m in Mood.allCases { XCTAssertEqual(t.songs[m]?.lines, Music.original(m).lines) }
    }

    /// `drawEverything` lists the drawings by hand. This notices one that was forgotten.
    func testEveryDrawingCanBeReplaced() throws {
        Theme.drawEverything()
        let names = Theme.originals.map(\.name)
        let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources/EmberwickCore/Art").standardized
        var found = 0
        for file in try FileManager.default.contentsOfDirectory(at: art, includingPropertiesForKeys: nil) {
            for part in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "skin(\"").dropFirst() {
                let name = String(part.prefix { $0 != "\"" })
                found += 1
                XCTAssertTrue(names.contains { $0 == name || $0.hasPrefix(name + ".") }, "\(name) is missing from drawEverything")
            }
        }
        XCTAssertGreaterThan(found, 40)
    }

    /// The studio finds the parts of a catalog entry by its source names.
    func testEveryDrawingIsInTheCatalog() {
        Theme.drawEverything()
        let catalog = Catalog().entries.flatMap(\.parts)
        for (name, _) in Theme.originals {
            XCTAssertTrue(catalog.contains { name == $0 || name.hasPrefix($0 + ".") }, "\(name) belongs to nothing in Catalog.swift")
        }
    }

    func testLaterBlocksWin() {
        let t = theme("by Ann\n\nsprite coin\nKK\nKK\n\nglow coin\n*.\n..\n\nby Bo\ncolor K 000001\n\nsprite coin\nWW\nWW\n")
        XCTAssertEqual(t.problems, [])
        XCTAssertEqual(t.author, "Ann, Bo")
        XCTAssertEqual(t.sprites["coin"]?.pixels, [Pal.white, Pal.white, Pal.white, Pal.white], "a new drawing starts without glow")
        XCTAssertEqual(t.colors[Pal.ink], 1)
    }

    /// People write these files by hand, and must never be able to crash the game with one.
    func testBadThemesAreExplained() {
        let bad = [
            "color K 12345", "color . 123456", "color ~ 123456", "color", "hello there", "sprite", "sprite a", "sprite a\nKK\nK", "sprite a\n~~",
            "sprite a\n00", "glow a\n**", "sprite a\nKK\n\nglow a\n*", "song", "song dance", "song wild", "song wild\nbpm 0", "song wild\npattern 2",
            "song wild\npattern 1\n.....", "song wild\nrows 4\norder 2\npattern 1", "song wild\ninstrument 1 A pulse25 volume=x",
            "song fen\ninstrument 1 A square", "song wild\ninstrument 1 A pulse25 =", "color é 123456", "song wild\nrows 99999999999999999999",
            "song wild\nrows 4\norder 1\npattern 1\n" + String(repeating: "C-41. ..... ..... ..... ..... .....\n", count: 4),
        ]
        for text in bad { XCTAssertEqual(theme(text).problems.count, 1, text) }
        var t = theme("sprite coin\nKK\nKK")
        XCTAssertNil(t.replacement(for: "coin", ItemArt.coin))
        XCTAssertEqual(t.problems, ["sprite coin is 2x2 but has to be 7x7"])
        // Any damage to a good file, too.
        let good = Theme.template()
        var rng = RNG(seed: 4)
        for _ in 0..<20 {
            var text = good
            for _ in 0..<400 { text[rng.int(0..<text.count)] = UInt8(rng.int(0..<256)) }
            for (_, s) in Theme(text).songs {
                var music = Music()
                music.fixed = s
                for _ in 0..<20_000 { _ = music.advance() }
            }
        }
    }

    /// Themes may put glowing pixels into drawings that the game recolors.
    func testRecoloringKeepsTheGlow() {
        let g = Pal.index("R") | Pal.glowBit
        XCTAssertEqual(Remap("R", "U").map[Int(g)], Pal.index("U") | Pal.glowBit)
        XCTAssertEqual(Remap.flash.map[0], 0)
    }

    // MARK: - Songs

    private func song(_ text: String) throws -> TrackerSong {
        let t = theme("song wild\n" + text)
        XCTAssertEqual(t.problems, [])
        return try XCTUnwrap(t.song(.fen))
    }

    /// A note lasts until the next one on its channel, also across patterns.
    func testNotesLastUntilTheNextOne() throws {
        let rest = " ..... ..... ..... ..... .....\n"
        let s = try song("bpm 120\nrows 4\norder 1 2\ninstrument 1 A saw volume=10 ring=1\npattern 1\n....." + rest + "A-41." + rest + "....." + rest + "....." + rest
            + "pattern 2\n....." + rest + "....." + rest + "==..." + rest + "C-518" + rest)
        XCTAssertEqual(s.length(0, 1, 0, looping: false), 5)
        XCTAssertEqual(s.length(0, 1, 0, looping: true), 4, "on one pattern it meets itself")
        XCTAssertEqual(s.length(1, 3, 0, looping: false), 2, "the song starts over")
        var music = Music()
        music.fixed = s
        var starts: [Int: Synth.Voice] = [:]
        for i in 0..<(Music.rowSamples(s) * 8) { for v in music.advance() { starts[i / Music.rowSamples(s)] = v } }
        XCTAssertEqual(starts.keys.sorted(), [1, 7])
        XCTAssertEqual(starts[1]!.freq, 440, accuracy: 0.01)
        XCTAssertEqual(starts[1]!.duration, Music.rowSamples(s) * 6)
        XCTAssertEqual(starts[7]!.volume, 0.1 * 8 / 15, accuracy: 0.001)
    }

    /// Themes from before there were songs for the day must sound as they did.
    func testTheNightsSongServesForTheDay() {
        func song(_ name: String, _ bpm: Int) -> String {
            "song \(name)\nbpm \(bpm)\nrows 4\norder 1\npattern 1\n" + String(repeating: "..... ..... ..... ..... ..... .....\n", count: 4) + "\n"
        }
        let t = theme(song("village", 90) + song("wild", 80) + song("fen", 70) + song("snow-day", 60))
        XCTAssertEqual(t.problems, [])
        XCTAssertEqual([Mood.villageDay, .autumnDay, .fenDay, .snowDay, .snow].map { t.song($0)?.bpm }, [90, 80, 70, 60, 80])
        XCTAssertNil(t.song(.battle))
    }

    /// By day there is a tune on top of chords. Every bar with a tune starts on a note of its chord, or it would sound wrong.
    func testSongsOfTheDayFitTheirChords() {
        for m in Mood.allCases where m.night != nil {
            let s = Music.original(m)
            XCTAssertNil(s.problem)
            XCTAssertGreaterThan(s.bpm, Music.original(m.night!).bpm)
            for p in s.order.indices where s.cell(p, 0, 0).note >= 0 {
                var chord: Set<Int> = []
                for row in 0..<s.rows { for c in [1, 2] where s.cell(p, row, c).note >= 0 { chord.insert(s.cell(p, row, c).note % 12) } }
                XCTAssertTrue(chord.contains(s.cell(p, 0, 0).note % 12), "\(m), bar \(p + 1)")
            }
        }
    }

    /// Fights are driven: something strikes on every row, there is a kick on every first beat, and they are faster than any other song.
    func testFightsHaveABeat() {
        let calm = Mood.allCases.filter { $0 != .battle && $0 != .boss }.map { Music.original($0).bpm }.max()!
        for m in [Mood.battle, .boss] {
            let s = Music.original(m)
            XCTAssertNil(s.problem)
            XCTAssertGreaterThan(s.bpm, calm)
            for p in s.order.indices {
                XCTAssertEqual(s.instruments[s.cell(p, 0, 3).instrument].name, "Kick", "\(m), bar \(p)")
                for row in 0..<s.rows { XCTAssertGreaterThanOrEqual(s.cell(p, row, 4).note, 0, "\(m), bar \(p), row \(row)") }
            }
        }
    }

    func testTheJukeboxPlaysAndStops() {
        var j = Jukebox()
        XCTAssertNil(j.load(Array(Music.original(.boss).lines.joined(separator: "\n").utf8)))
        j.play(position: 2, row: 0, looping: true)
        XCTAssertGreaterThan(j.render(8000).map(abs).max()!, 0.02)
        XCTAssertEqual(j.place / Music.original(.boss).rows, 2)
        j.stop()
        _ = j.render(Synth.sampleRate * 3)
        XCTAssertEqual(j.place, -1)
        XCTAssertLessThan(j.render(1000).map(abs).max()!, 0.001)
        // A shorter song must not leave it past the end.
        j.play(position: 7, row: 15, looping: false)
        XCTAssertNil(j.load(Array("rows 4\norder 1\npattern 1\n\(String(repeating: "..... ..... ..... ..... ..... .....\n", count: 4))".utf8)))
        _ = j.render(8000)
        XCTAssertNotNil(j.load(Array("rows 4".utf8)))
    }

    /// What is in docs/themes is offered to everyone, so it has to be in order.
    func testTheThemesInDocsWork() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../docs/themes").standardized
        let list = try String(contentsOf: folder.appendingPathComponent("list.txt"), encoding: .utf8).split(separator: "\n")
        XCTAssertFalse(list.isEmpty)
        Theme.drawEverything()
        for name in list {
            var t = Theme(Array(try Data(contentsOf: folder.appendingPathComponent(name + ".txt"))))
            for (sprite, original) in Theme.originals { _ = t.replacement(for: sprite, original) }
            XCTAssertEqual(t.problems, [], String(name))
            XCTAssertFalse(t.name.isEmpty)
            XCTAssertTrue(t.sprites.keys.allSatisfy { k in Theme.originals.contains { $0.name == k } })
        }
    }
}
