/// A reskin: other colors, drawings and songs than the game's own. Whatever a theme leaves out stays as it is.
///
/// A theme is a text file, made in docs/studio.html or by hand, and described in docs/themes/README.md. Files can
/// be layered: an artist's and a musician's go together by reading one after the other, and the last one wins.
public struct Theme {
    public private(set) var name = "", author = ""
    private(set) var colors: [UInt8: UInt32] = [:]
    /// By the names in `Water.colors`.
    private(set) var water: [String: RGB] = [:]
    private(set) var sprites: [String: Sprite] = [:]
    private(set) var songs: [Mood: TrackerSong] = [:]
    /// For the lands around the village that have none of their own.
    private var wild: TrackerSong?

    /// A theme without a song for the day has the one of the night all day long, as themes had before there were two.
    func song(_ m: Mood) -> TrackerSong? { songs[m] ?? (Mood.wilds.contains(m) ? wild : m.night.flatMap { song($0) }) }
    /// What could not be used, in words for the person who made the file.
    public private(set) var problems: [String] = []

    /// Set it before anything else happens. Each drawing is made once, on first use, and then stays.
    nonisolated(unsafe) public static var current = Theme()

    public init() {}

    public init(_ text: [UInt8]) { read(text) }

    // MARK: - Drawings

    /// Every drawing that can be replaced, as the game draws it by itself, in the order they were first used.
    nonisolated(unsafe) private(set) static var originals: [(name: String, sprite: Sprite)] = []

    static func skin(_ name: String, _ original: Sprite) -> Sprite {
        originals.append((name, original))
        return current.replacement(for: name, original) ?? original
    }

    mutating func replacement(for name: String, _ original: Sprite) -> Sprite? {
        guard let s = sprites[name] else { return nil }
        // The game places drawings, their lights and their footprints by these sizes.
        guard s.width == original.width && s.height == original.height else {
            problems.append("sprite " + name + " is " + Self.size(s) + " but has to be " + Self.size(original))
            return nil
        }
        return s
    }

    private static func size(_ s: Sprite) -> String { String(s.width) + "x" + String(s.height) }

    /// Makes every drawing now, so that `originals` and `problems` are complete.
    public static func drawEverything() {
        _ = (CharacterArt.legsStand, CharacterArt.legsStep, CharacterArt.legsSideStand, CharacterArt.legsSideStep, CharacterArt.hero, CharacterArt.heroCast)
        _ = (CharacterArt.elder, CharacterArt.smith, CharacterArt.baker, CharacterArt.child, CharacterArt.traders)
        _ = (MonsterArt.slime, MonsterArt.bigSlime, MonsterArt.bat, MonsterArt.husk, MonsterArt.golem, MonsterArt.golemRaised, MonsterArt.king)
        _ = (ItemArt.heartFull, ItemArt.heartEmpty, ItemArt.coin, ItemArt.coinThin, ItemArt.potion, ItemArt.purse, ItemArt.ember, ItemArt.charms, ItemArt.secret, ItemArt.lantern)
        _ = (Scenery.chest, Scenery.chestOpen, Scenery.sign, Scenery.houses, Scenery.greatLantern, Scenery.lamp, Scenery.clutter)
        _ = (BridgeArt.bridgePosts, BridgeArt.bridgePiles, BridgeArt.bridgeRails, BridgeArt.bridgeSideRails)
        _ = (ShrineArt.altars, ShrineArt.brazier, Scenery.gate)
        _ = (RuinArt.ruinFloor, RuinArt.ruinPlates, RuinArt.masonry, RuinArt.boulder)
        _ = (Scenery.trees, Scenery.bushes, Scenery.stump, Scenery.tallGrass, Scenery.stubble, Scenery.flowers)
        _ = (Scenery.mushrooms, Scenery.embers, Scenery.reeds, Scenery.lilies, Scenery.rocks, Scenery.litter, Scenery.ruins, Scenery.floes)
        for name in current.sprites.keys where !originals.contains(where: { $0.name == name }) {
            current.problems.append("there is no sprite called " + name)
        }
    }

    // MARK: - Reading

    private struct Line { var number: Int, text: ArraySlice<UInt8> }

    /// Blocks of lines with an empty line between them. The first word of a block says what it is.
    private mutating func read(_ text: [UInt8]) {
        var block: [Line] = [], number = 0
        for raw in text.split(separator: 10, omittingEmptySubsequences: false) {
            number += 1
            var line = raw
            while let c = line.last, c == 13 || c == 32 || c == 9 { line.removeLast() }
            if line.isEmpty {
                read(block)
                block = []
            } else if line.first != UInt8(ascii: "#") {
                block.append(Line(number: number, text: line))
            }
        }
        read(block)
    }

    static func words(_ line: ArraySlice<UInt8>) -> [String] { line.split(separator: 32).map { String(decoding: $0, as: UTF8.self) } }

    private mutating func read(_ block: [Line]) {
        guard let head = block.first else { return }
        let w = Self.words(head.text), rest = Array(block.dropFirst())
        switch w[0] {
        case "sprite", "glow":
            guard w.count == 2 else { return complain(head, w[0] + " needs a name") }
            if w[0] == "sprite" { readSprite(w[1], head, rest) } else { readGlow(w[1], head, rest) }
        case "song":
            let mood = Mood.allCases.first { $0.name == w.last }
            guard w.count == 2, mood != nil || w[1] == "wild" else {
                return complain(head, "a song has to be one of title, village, autumn, fen, snow, wild, battle and boss, or for the day village-day, autumn-day, fen-day and snow-day")
            }
            var song = TrackerSong()
            for line in rest {
                if let problem = song.read(line.text) { return complain(line, problem) }
            }
            if let problem = song.problem { return complain(head, problem) }
            if let mood { songs[mood] = song } else { wild = song }
        default:
            for line in block { readSetting(line) }
        }
    }

    private mutating func readSetting(_ line: Line) {
        let w = Self.words(line.text)
        // Everything after the first word, spaces included.
        let value = String(decoding: line.text.dropFirst(w[0].utf8.count + 1), as: UTF8.self)
        switch w[0] {
        case "name": name = value
        case "by": author = author.isEmpty || author == value ? value : author + ", " + value
        case "color":
            guard w.count == 3 else { return complain(line, "this should look like: color K 1A1423") }
            guard w[2].utf8.count == 6, let rgb = UInt32(w[2], radix: 16) else { return complain(line, w[2] + " is not a color") }
            if Water.colors.contains(where: { $0.name == w[1] }) {
                water[w[1]] = RGB(Float(rgb >> 16) / 255, Float(rgb >> 8 & 255) / 255, Float(rgb & 255) / 255)
            } else if w[1].utf8.count == 1, let key = w[1].utf8.first, let i = Pal.index(ascii: key), i != 0 {
                colors[i] = rgb
            } else {
                complain(line, "no color is called " + w[1])
            }
        default: complain(line, "\"" + w[0] + "\" means nothing here")
        }
    }

    private mutating func readSprite(_ name: String, _ head: Line, _ rows: [Line]) {
        guard let width = rows.first?.text.count else { return complain(head, "sprite " + name + " is empty") }
        var pixels: [UInt8] = []
        for r in rows {
            guard r.text.count == width else { return complain(r, "this row is " + String(r.text.count) + " wide, and the first is " + String(width)) }
            for c in r.text {
                // Open water is a marker for the renderer, not a color to draw with.
                guard let i = Pal.index(ascii: c), i != Pal.water else { return complain(r, "no color has the key " + String(decoding: [c], as: UTF8.self)) }
                pixels.append(i)
            }
        }
        sprites[name] = Sprite(width: width, height: rows.count, pixels: pixels)
    }

    /// `*` marks pixels that shine in the dark. It belongs to the sprite before it.
    private mutating func readGlow(_ name: String, _ head: Line, _ rows: [Line]) {
        guard var s = sprites[name] else { return complain(head, "sprite " + name + " has to come before its glow") }
        guard rows.count == s.height, rows.allSatisfy({ $0.text.count == s.width }) else { return complain(head, "this is not the size of sprite " + name) }
        for (y, r) in rows.enumerated() {
            for (x, c) in r.text.enumerated() where c == UInt8(ascii: "*") && s[x, y] != 0 { s[x, y] |= Pal.glowBit }
        }
        sprites[name] = s
    }

    private mutating func complain(_ line: Line, _ what: String) { problems.append("line " + String(line.number) + ": " + what) }

    // MARK: - Writing

    /// The game as it is, as a theme: something to start from.
    public static func template() -> [UInt8] {
        drawEverything()
        var out: [UInt8] = []
        func line(_ s: String) { out.append(contentsOf: s.utf8); out.append(10) }
        line("name Emberwick")
        func color(_ name: String, _ rgb: UInt32) {
            let hex = String(rgb, radix: 16, uppercase: true)
            line("color " + name + " " + String(repeating: "0", count: 6 - hex.utf8.count) + hex)
        }
        for i in 1..<Pal.count { color(String(decoding: [Pal.keys[i]], as: UTF8.self), Pal.originalRGB[i]) }
        for (name, c) in Water.colors {
            func byte(_ v: Float) -> UInt32 { UInt32((v * 255).rounded()) }
            color(name, byte(c.r) << 16 | byte(c.g) << 8 | byte(c.b))
        }
        for (name, s) in originals {
            line("\nsprite " + name)
            for y in 0..<s.height {
                for x in 0..<s.width { out.append(Pal.keys[Int(s[x, y] & Pal.colorMask)]) }
                out.append(10)
            }
            guard s.pixels.contains(where: { $0 & Pal.glowBit != 0 }) else { continue }
            line("\nglow " + name)
            for y in 0..<s.height {
                for x in 0..<s.width { out.append(UInt8(ascii: s[x, y] & Pal.glowBit != 0 ? "*" : ".")) }
                out.append(10)
            }
        }
        for m in Mood.allCases {
            line("\nsong " + m.name)
            for l in Music.original(m).lines { line(l) }
        }
        return out
    }
}

// MARK: - For the drawings

/// Wraps a drawing so that a theme can replace it. `name` is how the theme calls it: the name in the source, and for
/// one of several also the land and the number, such as `trees.meadow.3`.
func skin(_ name: String, _ s: Sprite) -> Sprite { Theme.skin(name, s) }

func skin(_ name: String, _ set: [Sprite]) -> [Sprite] { set.indices.map { Theme.skin(name + "." + String($0), set[$0]) } }

func skin(_ name: String, _ lands: [Biome: Sprite]) -> [Biome: Sprite] {
    var out: [Biome: Sprite] = [:]
    for b in Biome.allCases { if let s = lands[b] { out[b] = skin(name + "." + b.key, s) } }
    return out
}

func skin(_ name: String, _ lands: [Biome: [Sprite]]) -> [Biome: [Sprite]] {
    var out: [Biome: [Sprite]] = [:]
    for b in Biome.allCases { if let set = lands[b] { out[b] = skin(name + "." + b.key, set) } }
    return out
}
