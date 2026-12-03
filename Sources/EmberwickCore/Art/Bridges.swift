/// Bridges: a deck of boards painted per pixel, and posts and rails that stand on it.
/// Every land builds them from its own wood.
enum BridgeArt {
    /// How far apart the posts are, and how high the rail is above the deck.
    static let bay = 32, railHeight = 11

    static let bridgePosts: [Biome: Sprite] = skin("bridgePosts", inEveryLand(Sprite("""
    .KKKK.
    KTTtBK
    KtBBbK
    KKKKKK
    .KtbK.
    .KtbK.
    .KBbK.
    .KtbK.
    .KtbK.
    .KBbK.
    .KBbK.
    .KtbK.
    .KbdK.
    .KddK.
    """), snow: { s in
        s.fill(1, 0, 4, 1, Pal.index("W")); s.fill(0, 1, 6, 1, Pal.index("Z")); s[4, 1] = Pal.index("X"); s[5, 1] = Pal.index("x"); s[2, 2] = Pal.index("X")
    }))

    /// The part below the deck, down to the water.
    static let bridgePiles: [Biome: Sprite] = skin("bridgePiles", inEveryLand(Sprite("""
    KBbddK
    KBbddK
    KBbddK
    KbbddK
    KbdddK
    KbdddK
    .KKKK.
    """)))

    /// Along a bridge that runs east and west, from one post to the next.
    static let bridgeRails: [Biome: Sprite] = skin("bridgeRails", {
        var out = inEveryLand(beams(), snow: { s in
            for x in 0..<bay {
                // It lies on the top beam, with bare spots.
                guard (x * 7 + 3) % 32 > 5 else { continue }
                s[x, 0] = Pal.index("W")
                if x % 9 < 6 { s[x, 1] = Pal.index("X") }
            }
        })
        out[.autumn] = ropes()
        return out
    }())

    /// The same from above, along a bridge that runs north and south.
    static let bridgeSideRails: [Biome: Sprite] = skin("bridgeSideRails", {
        var beam = Sprite(width: 4, height: bay)
        for y in 0..<bay {
            let row = Pal.ramp(y % 13 == 9 ? "KBbK" : "KtBK")
            for x in 0..<4 { beam[x, y] = row[x] }
        }
        var out = inEveryLand(beam, snow: { s in
            for y in 0..<bay where (y * 5 + 1) % 32 > 6 { s[1, y] = Pal.index("W"); s[2, y] = Pal.index("X") }
        })
        var rope = Sprite(width: 4, height: bay)
        for y in 0..<bay {
            let row = Pal.ramp(y % 4 < 2 ? "KJjK" : "KjAK")
            for x in 0..<4 { rope[x, y] = row[x] }
        }
        out[.autumn] = rope
        return out
    }())

    private static func beams() -> Sprite {
        var s = Sprite(width: bay, height: railHeight)
        for x in 0..<bay {
            let knot = x % 13 == 8
            s[x, 0] = Pal.ink
            s[x, 1] = Pal.index(knot ? "B" : "t")
            s[x, 2] = Pal.index(knot ? "d" : x % 7 < 4 ? "B" : "b")
            s[x, 3] = Pal.ink
            s[x, 6] = Pal.ink
            s[x, 7] = Pal.index(x % 11 < 8 ? "B" : "b")
            s[x, 8] = Pal.ink
        }
        return s
    }

    /// Two ropes that sag between the posts.
    private static func ropes() -> Sprite {
        var s = Sprite(width: bay, height: railHeight)
        for (top, sag) in [(0, Float(3)), (5, 2)] {
            for x in 0..<bay {
                let u = (Float(x) + 0.5) / Float(bay) * 2 - 1
                let y = top + Int(((1 - u * u) * sag).rounded())
                s[x, y] = Pal.ink
                s[x, y + 1] = Pal.index(x % 4 < 2 ? "J" : "j")
                s[x, y + 2] = Pal.ink
            }
        }
        return s
    }

    /// Fresh wood in the meadow, silvery in the Cinderwood, dark and mossy in the fen.
    private static func inEveryLand(_ s: Sprite, snow: (inout Sprite) -> Void = { _ in }) -> [Biome: Sprite] {
        var white = Scenery.recolor(s, Remap("TtBbd", "9988d"))
        snow(&white)
        var mossy = Scenery.recolor(s, Remap("TtBbd", "887dk"))
        for y in 0..<s.height { for x in 0..<s.width where [Pal.index("T"), Pal.index("t")].contains(s[x, y]) && (x * 3 + y * 5) % 17 < 8 { mossy[x, y] = Pal.index("q") } }
        return [.meadow: s, .autumn: Scenery.recolor(s, Remap("TtBbd", "S9877")), .fen: mossy, .snow: white]
    }

    // MARK: - The deck

    /// Where one board ends and the next begins, over and over.
    private static let boards: [(start: Int, width: Int)] = [(0, 5), (5, 6), (11, 5), (16, 5), (21, 6), (27, 5)]
    /// From the gap between two boards to the light on their edges.
    private static let woods = [Pal.ramp("dbBt"), Pal.ramp("k789"), Pal.ramp("Kd78"), Pal.ramp("db89")]
    private static let noise = Noise(seed: 2203)

    /// The color `u` pixels along the bridge and `v` across it. `at` tells one bridge from another.
    static func deck(_ land: Biome, _ u: Int, _ v: Int, length: Int, at: Int) -> UInt8 {
        let wood = woods[land.rawValue], wide = Bridge.width * tileSize
        let k = boards.lastIndex { $0.start <= u % 32 }!, board = u / 32 * boards.count + k, across = u % 32 - boards[k].start
        let h = noise.hash(board + at, 17)
        // A beam lies across either end, where the path begins.
        if u == 0 || u == length - 1 || v == 0 || v == wide - 1 { return wood[0] }
        if across == boards[k].width - 1 { return wood[0] }
        // Boards are not all cut to the same length.
        if v == 1 && h & 3 == 0 || v == wide - 2 && h & 12 == 0 { return wood[0] }
        if let c = cover(land, u + at * 5, v, wide) { return c }
        if (v == 4 || v == wide - 5) && across == 2 { return wood[0] }
        if across == 0 { return h & 0x30 == 0 ? wood[2] : wood[3] }
        // Grain runs the long way, and every board has a tone of its own.
        let grain = noise.cell(board * 5 + across + at, v / 5 + 40)
        let pale = h % 7 == 0, dark = h % 5 == 1
        if grain > 0.86 { return wood[1] }
        if pale { return grain < 0.6 ? wood[3] : wood[2] }
        if dark { return grain < 0.45 ? wood[1] : wood[2] }
        return wood[2]
    }

    /// What lies on the boards, mostly along the sides where nobody walks.
    private static func cover(_ land: Biome, _ u: Int, _ v: Int, _ wide: Int) -> UInt8? {
        let side = Float(min(v, wide - 1 - v)), n = noise.value(Float(u) * 0.16, Float(v) * 0.2 + (v > wide / 2 ? 50 : 0))
        switch land {
        case .meadow: return nil
        case .autumn:
            let h = noise.hash(u / 5 + 900, v / 5)
            guard h % 11 == 0, u % 5 < 2, v % 5 < 2, u % 5 + v % 5 < 2 else { return nil }
            return Pal.index(h & 0x100 == 0 ? "O" : h & 0x200 == 0 ? "R" : "y")
        case .fen:
            let moss = n - side * 0.05
            return moss > 0.52 ? Pal.index("q") : moss > 0.45 ? Pal.index("M") : nil
        case .snow:
            let snow = n - side * 0.055
            return snow > 0.38 ? Pal.index("Z") : snow > 0.30 ? Pal.index("X") : nil
        }
    }

    /// The side of the deck seen from the south: the ends of the boards, then the beam that carries them.
    static func edge(_ land: Biome, _ u: Int, _ row: Int) -> UInt8 {
        let wood = woods[land.rawValue]
        let k = boards.lastIndex { $0.start <= u % 32 }!
        switch row {
        case 0: return u % 32 - boards[k].start == boards[k].width - 1 ? wood[0] : wood[2]
        case 1: return wood[0]
        case 2: return wood[1]
        default: return Pal.ink
        }
    }
    static let edgeRows = 4
}
