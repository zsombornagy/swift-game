/// The room with the stones that can be pushed. Both the stones and the plates carry the same sign.
enum RuinArt {
    static let sign = ["..#..", ".###.", "##.##", ".###.", "..#.."]

    private static func carve(_ s: inout Sprite, _ x: Int, _ y: Int, _ c: UInt8, _ size: Int = 2) {
        for (j, row) in sign.enumerated() {
            for (i, mark) in row.utf8.enumerated() where mark == 35 { s.fill(x + i * size, y + j * size, size, size, c) }
        }
    }

    private static func moss(_ s: inout Sprite, _ rng: inout RNG, _ n: Int, rows: Range<Int>) {
        let c = Pal.ramp("hw")
        for _ in 0..<n {
            let x = rng.int(0..<s.width), y = rng.int(rows)
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (-1, 0)] where s[x + dx, y + dy] != 0 && s[x + dx, y + dy] != Pal.ink { s[x + dx, y + dy] = c[(dx + dy) & 1] }
        }
    }

    static let ruinFloor: [Sprite] = skin("ruinFloor", (0..<6).map { v in
        var rng = RNG(seed: UInt64(v + 900)), s = Sprite(width: 16, height: 16)
        // Darker than the top of the walls, so that one sees where one can go.
        let c = Pal.ramp("KknN")
        s.fill(0, 0, 16, 16, c[1])
        s.fill(1, 1, 14, 14, c[2])
        s.fill(1, 1, 14, 1, c[3])
        s.fill(1, 1, 1, 13, c[3])
        // Worn and cracked.
        for _ in 0..<5 { s[rng.int(2..<14), rng.int(2..<14)] = c[1] }
        if v % 3 == 0 {
            var x = rng.int(4..<11)
            for y in 1..<(8 + v) { s[x, y] = c[1]; x += rng.int(0..<3) - 1 }
        }
        moss(&s, &rng, v % 2 == 0 ? 3 : 8, rows: 0..<16)
        return s
    })

    /// Bare, and with a stone on it.
    static let ruinPlates: [Sprite] = skin("ruinPlates", [false, true].map { lit in
        var s = Sprite(width: 16, height: 16)
        let c = Pal.ramp("KnNs")
        s.fill(0, 0, 16, 16, c[2])
        s.fill(1, 1, 14, 14, c[0])
        s.fill(2, 2, 12, 12, c[1])
        carve(&s, 3, 3, lit ? Pal.index("Y") | Pal.glowBit : Pal.index("O"))
        return s
    })

    static let masonry: [Sprite] = skin("masonry", (0..<6).map { v in
        var rng = RNG(seed: UInt64(v + 950)), s = Sprite(width: 16, height: 30)
        let c = Pal.ramp("knNsS"), high = [12, 14, 11, 13, 7, 12][v], front = 30 - high, top = front - 16
        s.fill(0, top, 16, 16, c[3])
        s.fill(0, top, 16, 1, c[4])
        s.fill(0, top + 15, 16, 1, c[4])
        // Two rows of blocks, laid crosswise.
        s.fill(0, front, 16, high, c[2])
        let half = front + high / 2
        s.fill(0, half, 16, 1, c[1])
        let joint = rng.int(5..<11)
        s.fill(joint, front, 1, high / 2, c[1])
        s.fill((joint + 8) % 16, half, 1, high - high / 2, c[1])
        s.fill(0, 29, 16, 1, c[0])
        s.fill(0, 28, 16, 1, c[1])
        for _ in 0..<7 { s[rng.int(1..<15), top + rng.int(1..<14)] = c[2] }
        s.fill(rng.int(2..<12), top + 1, 1, 14, c[2])
        moss(&s, &rng, v % 2 == 0 ? 9 : 4, rows: top..<(top + 15))
        moss(&s, &rng, 3, rows: front..<29)
        return s
    })

    /// Some pieces are lower than others.
    static func gapAbove(_ s: Sprite) -> Int { (0..<s.height).first { s[s.width / 2, $0] != 0 } ?? 0 }

    /// Waiting, and at rest on a plate.
    static let boulder: [Sprite] = skin("boulder", [false, true].map { lit in
        var s = Sprite(width: 16, height: 25)
        let c = Pal.ramp("789jJ")
        s.fill(1, 1, 14, 23, c[1])
        s.fill(2, 1, 12, 10, c[3])
        s.fill(1, 2, 14, 8, c[3])
        s.fill(2, 1, 12, 1, c[4])
        s.fill(1, 10, 14, 2, c[4])
        s.fill(1, 12, 14, 12, c[2])
        s.fill(13, 12, 2, 12, c[1])
        s.fill(1, 23, 14, 1, c[0])
        carve(&s, 3, 13, lit ? Pal.index("Y") | Pal.glowBit : c[0])
        for (x, y) in [(4, 4), (5, 4), (10, 7), (11, 6), (7, 8)] { s[x, y] = c[2] }
        return s.outlined()
    })
}
