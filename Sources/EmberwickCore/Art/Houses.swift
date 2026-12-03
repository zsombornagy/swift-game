/// A building in the village, with the places its light and smoke come from in
/// pixels of the drawing.
struct House: Sendable {
    var sprite: Sprite
    var lights: [(x: Int, color: RGB)]
    var smoke: (x: Int, y: Int)?
}

/// One drawing for every `HouseKind`, in that order. All are 72 pixels wide and stand on the bottom row of a 76 pixel drawing.
extension Scenery {
    static let houses: [House] = {
        var all = HouseKind.allCases.map { (kind: HouseKind) -> House in
            switch kind {
            case .elderHall: elderHall()
            case .smithy: smithy()
            case .bakery: bakery()
            case .cottage: cottage()
            case .barn: barn()
            case .meadowHut: hut(.meadow)
            case .autumnHut: hut(.autumn)
            case .fenHut: hut(.fen)
            case .snowHut: hut(.snow)
            }
        }
        for (i, s) in skin("houses", all.map { $0.sprite }).enumerated() { all[i].sprite = s }
        return all
    }()
    /// The ones before it stand in the village.
    static let firstHut = HouseKind.meadowHut.rawValue

    private static let ground = 74

    // MARK: - Parts

    private static func lit(_ c: Character) -> UInt8 { Pal.index(c) | Pal.glowBit }

    /// Overlapping shingles, darker toward the right and the eaves. `inset` is
    /// how far each row falls short of both ends.
    private static func shingles(_ s: inout Sprite, x: Range<Int>, y: Range<Int>, _ ramp: String, inset: (Int) -> Int) {
        let r = Pal.ramp(ramp)
        for yy in y {
            let i = inset(yy - y.lowerBound), left = x.lowerBound + i, right = x.upperBound - i
            let row = (yy - y.lowerBound) / 5, ly = (yy - y.lowerBound) % 5
            for xx in left..<max(left, right) {
                let lx = (xx + row * 4) % 8
                var c = r[1]
                if ly == 4 || lx == 0 && ly > 1 || xx > right - 6 { c = r[0] }
                else if ly == 0 && lx < 5 && xx < right - 20 { c = r[2] }
                s[xx, yy] = c
            }
        }
        s.fill(x.lowerBound, y.upperBound, x.count, 1, Pal.ink)
    }

    private static func plaster(_ s: inout Sprite, _ x: Int, _ y: Int, _ w: Int) {
        let c = Pal.ramp("tT")
        s.fill(x, y, w, ground - y, c[1])
        s.fill(x, y, w, 4, c[0])
        for yy in (y + 4)..<ground { for xx in x..<(x + w) where (xx * 7 + yy * 13) % 41 == 0 { s[xx, yy] = c[0] } }
    }

    private static func post(_ s: inout Sprite, _ x: Int, _ y: Int) {
        s.fill(x, y, 3, ground - y, Pal.index("b"))
        s.fill(x, y, 1, ground - y, Pal.index("B"))
    }

    private static func plinth(_ s: inout Sprite, _ x: Int, _ w: Int) {
        s.fill(x, ground - 3, w, 3, Pal.index("n"))
        for xx in stride(from: x + 1, to: x + w - 3, by: 6) { s.fill(xx, ground - 3, 4, 2, Pal.index("N")) }
    }

    private static func door(_ s: inout Sprite, _ x: Int, _ w: Int, _ h: Int) {
        let c = Pal.ramp("dbB"), y = ground - h
        s.fill(x, y, w, h, c[0])
        s.fill(x + 1, y + 1, w - 2, h - 1, c[1])
        for xx in stride(from: x + 4, to: x + w - 2, by: 4) { s.fill(xx, y + 1, 1, h - 1, c[0]) }
        s.fill(x + 1, y + 1, w - 2, 1, c[2])
        s.fill(x + w - 4, y + h / 2, 2, 2, Pal.index("y"))
    }

    private static func window(_ s: inout Sprite, _ x: Int, _ y: Int, _ w: Int = 9, _ h: Int = 8) {
        let frame = Pal.index("d")
        s.fill(x, y, w, h, frame)
        s.fill(x + 1, y + 1, w - 2, h - 2, lit("y"))
        s.fill(x + 1, y + 1, 3, 2, lit("Y"))
        s.fill(x + w / 2, y + 1, 1, h - 2, frame)
        s.fill(x + 1, y + h / 2, w - 2, 1, frame)
    }

    private static func flowerBox(_ s: inout Sprite, _ x: Int, _ y: Int) {
        s.fill(x, y, 11, 3, Pal.index("d"))
        s.fill(x, y, 11, 1, Pal.index("B"))
        for k in 0..<5 { s[x + 1 + k * 2, y - 1] = Pal.index("h"); s[x + 1 + k * 2, y - 2] = Pal.index(["P", "y", "W"][k % 3]) }
    }

    /// Courses of blocks, each with a bright top and a dark joint.
    private static func masonry(_ s: inout Sprite, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ ramp: String, block: Int = 7, course: Int = 4) {
        let c = Pal.ramp(ramp)
        for yy in 0..<h {
            for xx in 0..<w {
                let row = yy / course, lx = (xx + row * (block / 2)) % block, ly = yy % course
                let joint = ly == course - 1 || lx == block - 1
                let odd = ((xx + row * (block / 2)) / block * 5 + row * 3) % 7 == 0
                s[x + xx, y + yy] = joint ? c[0] : ly == 0 || odd ? c[2] : c[1]
            }
        }
        s.fill(x + w - 2, y, 2, h, c[0])
    }

    private static func chimney(_ s: inout Sprite, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ ramp: String) {
        masonry(&s, x, y, w, h, ramp)
        s.fill(x - 1, y, w + 2, 2, Pal.ramp(ramp)[2])
        s.fill(x - 1, y + 2, w + 2, 1, Pal.ramp(ramp)[0])
    }

    // MARK: - Buildings

    /// The oldest house: a tall front gable with a stained glass window, and a lantern either side of the door.
    private static func elderHall() -> House {
        var s = Sprite(width: 72, height: 76)
        plaster(&s, 6, 46, 60)
        for x in [6, 63] { post(&s, x, 46) }
        window(&s, 10, 52); window(&s, 53, 52)
        plinth(&s, 6, 60)
        shingles(&s, x: 2..<70, y: 16..<49, "pvV") { max(0, 8 - $0 / 2) }

        // The gable stands in front of the roof.
        let wood = Pal.ramp("dbB"), tile = Pal.ramp("pvV")
        plaster(&s, 21, 36, 30)
        for y in 4..<40 {
            let half = (y - 4) * 19 / 36 + 1
            for x in (36 - half)..<(36 + half) { s[x, y] = Pal.index(y > 33 || (x * 7 + y * 13) % 41 == 0 ? "t" : "T") }
            for k in 0..<4 {
                s[36 - half - k, y] = k == 0 ? Pal.ink : tile[k == 3 ? 2 : 1]
                s[35 + half + k, y] = k == 0 ? Pal.ink : tile[k == 3 ? 0 : 1]
            }
        }
        s.fill(19, 40, 34, 2, wood[1]); s.fill(19, 40, 34, 1, wood[2])
        for x in [21, 48] { post(&s, x, 42) }
        // Four colours of glass.
        for y in -7...7 {
            for x in -7...7 where x * x + y * y < 54 {
                let pane = x < 0 ? (y < 0 ? "C" : "V") : (y < 0 ? "y" : "P")
                s[36 + x, 28 + y] = x * x + y * y > 34 ? wood[1] : x == 0 || y == 0 ? wood[0] : lit(Character(pane))
            }
        }
        door(&s, 29, 14, 24)
        s.fill(28, 49, 16, 2, wood[2])
        s.fill(36, 52, 1, 22, wood[0])
        for x in [25, 45] {
            s.fill(x, 54, 3, 1, Pal.index("n")); s.fill(x, 55, 3, 4, lit("O")); s.fill(x + 1, 56, 1, 2, lit("Y")); s.fill(x, 59, 3, 1, Pal.index("n"))
        }
        plinth(&s, 21, 8); plinth(&s, 43, 8)
        // A gilded flame on the ridge.
        s.fill(35, 1, 2, 4, Pal.index("O")); s[35, 1] = Pal.index("y"); s[36, 2] = Pal.index("Y")
        return House(sprite: s.outlined(), lights: [(15, Light.window), (36, Light.window), (57, Light.window)], smoke: nil)
    }

    /// Stone walls, a slate roof, a great chimney and a forge open to the yard.
    private static func smithy() -> House {
        var s = Sprite(width: 72, height: 76)
        masonry(&s, 5, 44, 62, 30, "nNs", block: 8, course: 5)
        shingles(&s, x: 2..<70, y: 24..<47, "uEx") { max(0, 9 - $0) }
        chimney(&s, 11, 3, 17, 34, "nNs")
        s.fill(13, 3, 13, 1, lit("o"))

        // The forge, under a heavy beam.
        s.fill(8, 50, 31, 24, Pal.index("k"))
        s.fill(7, 48, 33, 3, Pal.index("b")); s.fill(7, 48, 33, 1, Pal.index("B"))
        masonry(&s, 9, 62, 15, 12, "kn8")
        for (y, half, c) in [(61, 7, "o"), (60, 6, "o"), (59, 6, "O"), (58, 5, "O"), (57, 4, "y"), (56, 3, "O"), (55, 2, "o"), (54, 1, "o")] as [(Int, Int, Character)] {
            s.fill(16 - half, y, half * 2, 1, lit(c))
        }
        s.fill(13, 59, 6, 2, lit("Y"))
        // The anvil on its block.
        s.fill(26, 61, 12, 2, Pal.index("s")); s.fill(24, 61, 3, 1, Pal.index("s")); s.fill(27, 63, 9, 1, Pal.index("N"))
        s.fill(29, 64, 5, 2, Pal.index("N")); s.fill(27, 66, 9, 2, Pal.index("n"))
        s.fill(27, 68, 9, 6, Pal.index("b")); s.fill(27, 68, 9, 1, Pal.index("t")); s.fill(27, 69, 1, 5, Pal.index("B"))

        door(&s, 43, 12, 22)
        // A sword and a hammer on a board.
        s.fill(57, 51, 9, 15, Pal.index("d")); s.fill(58, 52, 7, 13, Pal.index("B"))
        s.fill(59, 53, 1, 8, Pal.index("W")); s.fill(58, 61, 3, 1, Pal.index("y")); s.fill(59, 62, 1, 2, Pal.index("d"))
        s.fill(62, 54, 3, 3, Pal.index("S")); s.fill(63, 57, 1, 7, Pal.index("d"))
        return House(sprite: s.outlined(), lights: [(17, Light.fire), (28, Light.fire)], smoke: (19, 0))
    }

    /// Thatch, a striped awning over the counter, and a brick oven built onto the side.
    private static func bakery() -> House {
        var s = Sprite(width: 72, height: 76)
        plaster(&s, 5, 44, 54)
        for x in [5, 37, 55] { post(&s, x, 44) }
        // The oven and its chimney.
        masonry(&s, 58, 44, 9, 14, "rRP")
        for y in 55..<60 { s.fill(59 - y + 55, y, 6 + (y - 55) * 2, 1, Pal.index(y == 55 ? "P" : "R")) }
        masonry(&s, 55, 60, 15, 14, "rRP", block: 6)
        s.fill(58, 65, 8, 9, Pal.index("k")); s.fill(59, 64, 6, 1, Pal.index("k"))
        s.fill(59, 70, 6, 3, lit("o")); s.fill(60, 69, 4, 3, lit("O")); s.fill(61, 70, 2, 2, lit("Y"))

        // Straw hangs in strands, bound by a ridge.
        let straw = Pal.ramp("BAejy"), strands = Noise(seed: 31)
        for y in 10..<50 {
            let up = Float(50 - y) / 40
            let half = Int(34 * (1 - up * up * up * up * 0.42))
            for x in (35 - half)..<(35 + half) {
                // The eaves are cut a little unevenly.
                if y > 47 && strands.cell(x / 2, 7) < 0.4 { continue }
                let side = Float(x - 35) / Float(half)
                let tone = 2.5 - side * 1.2 + up * 0.8 + (strands.cell(x, (y + x * 5 % 7) / 7) - 0.5) * 1.3 - (y > 45 ? 1.2 : 0)
                s[x, y] = straw[clamp(Int(tone), 0, 4)]
            }
        }
        s.fill(16, 9, 38, 4, straw[1]); s.fill(16, 9, 38, 1, straw[3])
        for x in stride(from: 17, to: 53, by: 5) { for k in 0..<4 { s[x + k, 9 + k] = straw[0] } }
        chimney(&s, 55, 4, 9, 24, "rRP")

        // The shop window, with the morning's loaves on the counter.
        s.fill(9, 53, 27, 14, Pal.index("d"))
        s.fill(10, 54, 25, 12, lit("y")); s.fill(10, 56, 25, 3, lit("Y"))
        for (x, w) in [(11, 7), (20, 5), (27, 7)] {
            s.fill(x, 61, w, 5, Pal.index("b")); s.fill(x + 1, 60, w - 2, 1, Pal.index("b"))
            s.fill(x + 1, 61, w - 2, 3, Pal.index("O")); s.fill(x + 1, 64, w - 2, 1, Pal.index("o"))
            for k in stride(from: x + 2, to: x + w - 1, by: 2) { s[k, 61] = Pal.index("Y") }
        }
        s.fill(7, 66, 31, 2, Pal.index("t")); s.fill(7, 68, 31, 1, Pal.index("b"))
        for x in 7..<38 {
            let red = (x - 7) / 4 % 2 == 0, drop = (x - 7) % 4 == 0 || (x - 7) % 4 == 3 ? 6 : 7
            for k in 0..<drop { s[x, 50 + k] = Pal.index(red ? (k == 0 ? "P" : k > 4 ? "r" : "R") : (k > 4 ? "s" : "W")) }
        }
        door(&s, 41, 13, 21)
        plinth(&s, 5, 36)
        return House(sprite: s.outlined(), lights: [(22, Light.window), (61, Light.fire)], smoke: (59, 1))
    }

    /// Small and lived in, with a lean-to, and a kite that did not come down.
    private static func cottage() -> House {
        var s = Sprite(width: 72, height: 76)
        // The lean-to, stacked with firewood.
        s.fill(48, 56, 19, 18, Pal.index("d"))
        for row in 0..<3 {
            for k in 0..<4 {
                let x = 51 + k * 4 - (row & 1) * 2, y = 62 + row * 4
                s.fill(x, y, 3, 3, Pal.index("t")); s[x + 1, y + 1] = Pal.index("B"); s.fill(x, y + 3, 3, 1, Pal.index("b"))
            }
        }
        post(&s, 64, 56)
        for y in 48..<57 { for x in 48..<(52 + (y - 48) * 2 + 1) { s[x, y] = Pal.index(y == 56 ? "u" : (x + y * 2) % 7 == 0 ? "U" : "c") } }

        plaster(&s, 8, 48, 42)
        for x in [8, 47] { post(&s, x, 48) }
        s.fill(8, 63, 42, 2, Pal.index("b"))
        window(&s, 13, 53)
        flowerBox(&s, 12, 62)
        door(&s, 29, 13, 21)
        plinth(&s, 8, 21); plinth(&s, 42, 8)
        chimney(&s, 13, 13, 8, 20, "nNs")
        shingles(&s, x: 3..<55, y: 22..<51, "rRP") { max(0, 12 - $0 / 2) }
        chimney(&s, 14, 13, 8, 15, "nNs")
        // A patch where the rain came in.
        s.fill(14, 39, 10, 7, Pal.index("b")); s.fill(14, 39, 10, 1, Pal.index("B")); s.fill(14, 42, 10, 1, Pal.index("d"))
        // The kite and its tail.
        for y in -7...7 {
            let half = y < 0 ? 7 + y : (7 - y) * 5 / 7
            for x in -half...half where half >= 0 { s[43 + x, 26 + y] = Pal.index(x == 0 || y == 0 ? "d" : (x < 0) == (y < 0) ? "y" : "C") }
        }
        for k in 0..<13 { s[43 + [0, 1, 2, 2, 1, 0][k % 6] + k / 3, 34 + k] = Pal.index(k % 4 == 3 ? "W" : "Y") }
        return House(sprite: s.outlined(), lights: [(17, Light.window)], smoke: (18, 10))
    }

    /// Crooked boards under a heap of moss, with flasks glowing in the hatch.
    private static func hut(_ land: Biome) -> House {
        var s = Sprite(width: 72, height: 76)
        let board = Pal.ramp("dbB"), moss = Pal.ramp(["gGhwH", "7oaOe", "gmMqQ", "ExXZW"][land.rawValue]), strands = Noise(seed: 57)
        for y in 44..<ground {
            for x in 11..<60 { s[x, y] = board[(x + y / 11) % 6 == 0 ? 0 : strands.cell(x / 6, y / 5) < 0.3 ? 2 : 1] }
        }
        for x in [11, 57] { post(&s, x, 46) }
        chimney(&s, 49, 6, 8, 24, "zDs")

        // The roof leans to one side, and moss hangs from its edge.
        for y in 13..<54 {
            let up = max(0, Float(50 - y) / 37), half = Int(33 * max(0, 1 - up * up).squareRoot()), middle = 35 + Int(up * up * 5)
            for x in (middle - half)..<(middle + half) {
                if y > 48 && strands.cell(x / 2, 3) * 6 < Float(y - 48) { continue }
                let side = Float(x - middle) / Float(max(1, half))
                let tone = 2.5 - side * 1.3 + up * 0.7 + (strands.cell(x / 2, (y + x * 3 % 5) / 5) - 0.5) * 1.8 - (y > 46 ? 1.1 : 0)
                s[x, y] = moss[clamp(Int(tone), 0, 4)]
            }
        }
        for (x, y, r) in [(20, 30, 3), (27, 35, 2), (45, 22, 2)] {
            if land == .snow { continue }
            if land == .meadow {
                // Daisies instead of toadstools.
                s.fill(x - 1, y - 1, 3, 1, Pal.white); s.fill(x, y - 2, 1, 3, Pal.white); s[x, y - 1] = Pal.index("y")
                s.fill(x + 5, y + 5, 2, 1, Pal.index("V")); s.fill(x - 6, y + 4, 2, 1, Pal.index("y"))
                continue
            }
            s.fill(x - 1, y, 2, 4, Pal.index("S"))
            for k in 0..<r { s.fill(x - r + k - 1, y - 1 - k, 2 * (r - k) + 2, 1, Pal.index(k == 0 ? "r" : "R")) }
            s[x - 1, y - 2] = Pal.index("W")
        }

        // The hatch and what is for sale.
        s.fill(16, 54, 21, 13, board[0])
        s.fill(17, 55, 19, 11, lit("y")); s.fill(17, 55, 19, 2, lit("O"))
        for (x, a, b) in [(18, "R", "P"), (24, "G", "H"), (30, "v", "V")] as [(Int, Character, Character)] {
            s.fill(x + 1, 58, 2, 3, Pal.index("S")); s.fill(x, 61, 4, 5, lit(a)); s.fill(x, 61, 2, 2, lit(b))
        }
        s.fill(14, 66, 25, 2, Pal.index("t")); s.fill(14, 68, 25, 1, board[0])
        door(&s, 42, 12, 20)
        // A lamp with the light of the land in it.
        let lamp: Character = ["y", "O", "l", "C"][land.rawValue]
        let shine: RGB = [Light.window, Light.fire, Light.moss, Light.ice][land.rawValue]
        s.fill(39, 54, 1, 3, Pal.ink); s.fill(38, 57, 3, 4, lit(lamp)); s.fill(38, 61, 3, 1, Pal.index("n"))
        plinth(&s, 11, 28); plinth(&s, 54, 6)
        return House(sprite: s.outlined(), lights: [(26, Light.window), (39, shine)], smoke: (53, 3))
    }

    /// Red boards with white trim, and hay in the loft.
    private static func barn() -> House {
        var s = Sprite(width: 72, height: 76)
        let board = Pal.ramp("rR"), trim = Pal.ramp("sS"), tile = Pal.ramp("gGh")
        for y in 5..<ground {
            // The roof breaks halfway down, as barn roofs do.
            let half = y < 22 ? 5 + (y - 5) * 20 / 17 : y < 44 ? 25 + (y - 22) * 6 / 22 : 28
            for x in (36 - half)..<(36 + half) { s[x, y] = board[(x + 2) % 5 == 0 || y < 44 && half - abs(x - 36) < 4 ? 0 : 1] }
            guard y < 46 else { continue }
            for k in 0..<5 {
                s[36 - half - k + 2, y] = k == 0 ? trim[1] : k == 1 ? Pal.ink : tile[k == 4 ? 2 : 1]
                s[35 + half + k - 2, y] = k == 0 ? trim[0] : k == 1 ? Pal.ink : tile[k == 4 ? 0 : 1]
            }
        }
        s.fill(30, 3, 12, 3, tile[1]); s.fill(30, 3, 12, 1, tile[2])
        s.fill(8, 44, 56, 2, trim[1]); s.fill(8, 46, 56, 1, board[0])
        for x in [8, 62] { s.fill(x, 46, 2, 28, trim[x == 8 ? 1 : 0]) }
        // The loft.
        s.fill(27, 20, 18, 17, trim[1]); s.fill(29, 22, 14, 13, Pal.index("k"))
        let hay = Pal.ramp("Btey"), straws = Noise(seed: 12)
        for x in 28..<44 {
            let top = 28 + abs(x - 36) / 3 + Int(straws.cell(x, 1) * 3)
            for y in top..<(35 + Int(straws.cell(x, 2) * 5)) { s[x, y] = hay[min(3, Int(straws.cell(x, y) * 4))] }
        }
        // Double doors with crossed braces.
        s.fill(19, 49, 34, 25, trim[1])
        for left in [21, 37] {
            s.fill(left, 51, 14, 23, board[1])
            for x in stride(from: left + 3, to: left + 14, by: 4) { s.fill(x, 51, 1, 23, board[0]) }
            for k in 0..<23 {
                let x = left + k * 12 / 22
                s.fill(x, 51 + k, 2, 1, trim[1]); s.fill(2 * left + 12 - x, 51 + k, 2, 1, trim[0])
            }
        }
        s.fill(35, 51, 2, 23, trim[0])
        // A lamp on a hook for late calvings.
        s.fill(13, 52, 3, 1, Pal.index("n")); s.fill(13, 53, 3, 4, lit("O")); s.fill(14, 54, 1, 2, lit("Y"))
        return House(sprite: s.outlined(), lights: [(14, Light.window)], smoke: nil)
    }
}
