/// Shrines, lamps and ruins.
extension Scenery {
    static let walls: [Sprite] = (0..<4).map { v in
        var rng = RNG(seed: UInt64(v + 20))
        var s = Sprite(width: 16, height: 28)
        let top = v == 2 ? 5 : 0
        let r = Pal.ramp("KnNsS")
        s.fill(0, top, 16, 28 - top, r[2])
        s.fill(0, top, 16, 10, r[3])
        s.fill(0, top, 16, 1, r[4])
        s.fill(0, top, 1, 10, r[4])
        for _ in 0..<7 { s[rng.int(1..<15), top + rng.int(2..<9)] = r[2] }
        s.fill(0, top + 10, 16, 1, r[0])
        for row in 0..<3 {
            let y = top + 11 + row * 6
            s.fill(0, y, 16, 1, r[3])
            s.fill(0, y + 5, 16, 1, r[0])
            s.fill(row & 1 == 0 ? 7 : 2, y, 1, 6, r[0])
            s.fill(row & 1 == 0 ? 15 : 10, y, 1, 6, r[1])
        }
        s.fill(0, 24, 16, 4, r[1])
        s.fill(0, 27, 16, 1, r[0])
        if v != 1 {
            let moss = Pal.ramp("Gh")
            for _ in 0..<14 {
                let x = rng.int(0..<16), h = rng.int(1..<5)
                for k in 0..<h { s[x, top + 8 + k] = moss[k & 1] }
            }
        }
        return s
    }

    static let gate = Sprite("""
    K.....K.
    Kv...KvK
    KVK..KVK
    KvVKKvVK
    .KvVKvK.
    .KvvVvK.
    KvVKvvVK
    KvK.KvVK
    KVKKvVvK
    KvVvVKvK
    .KvvvKK.
    KKpvvpK.
    KvpKvvpK
    KpK.KpvK
    KpKKKppK
    .KpppppK
    ..KKKKK.
    """, mirrored: true)

    static let pedestal = Sprite("""
    .KKKKKKKKK
    KSSSSSSSSS
    KSsssssssy
    KNNNNNNNNN
    .KKNNNNNNN
    ..KNsNNNNO
    ..KNsNNNOy
    ..KNsNNNNO
    ..KNsNNNNN
    .KNssNNNNN
    KNsssssNNN
    KnnnnnnnnN
    .KKKKKKKKK
    """, mirrored: true)

    static let greatLantern: Sprite = {
        var s = Sprite(width: 34, height: 66)
        let stone = Pal.ramp("nNsS"), brass = Pal.ramp("boOy")
        func slab(_ y: Int, _ h: Int, _ half: Int) {
            for yy in y..<(y + h) {
                for x in (17 - half)..<(17 + half) {
                    let t = Float(x - 17 + half) / Float(2 * half)
                    s[x, yy] = t < 0.12 ? stone[3] : t < 0.4 ? stone[2] : t < 0.78 ? stone[1] : stone[0]
                }
            }
            for x in (17 - half)..<(17 + half) { s[x, y] = stone[3]; s[x, y + h - 1] = stone[0] }
        }
        slab(58, 7, 15)
        slab(52, 6, 11)
        slab(28, 24, 5)
        slab(25, 4, 9)
        // Cage
        for y in 8..<25 {
            for x in 9..<25 {
                let bar = x == 9 || x == 10 || x == 16 || x == 17 || x == 23 || x == 24
                s[x, y] = bar ? brass[x < 17 ? 2 : 1] : Pal.ink
            }
        }
        s.fill(8, 23, 18, 2, brass[1])
        s.fill(8, 7, 18, 2, brass[3])
        for k in 0..<6 { s.fill(10 + k, 6 - k, 14 - 2 * k, 1, brass[k & 1 == 0 ? 2 : 1]) }
        return s.outlined()
    }()

    static let torch = Sprite("""
    KNSSsNnK
    .KNsNnK.
    ..KNnK..
    ..KNnK..
    ..KNnK..
    .KNsNnK.
    .KKKKKK.
    """)

    static let lamp: Sprite = {
        var s = Sprite(width: 10, height: 27)
        let wood = Pal.ramp("dbB"), iron = Pal.ramp("knNs")
        s.fill(4, 8, 2, 18, wood[1])
        s.fill(4, 8, 1, 18, wood[2])
        s.fill(3, 24, 4, 2, wood[0])
        // An iron basket holds the fire.
        s.fill(2, 4, 6, 1, iron[2])
        s.fill(3, 5, 4, 3, iron[1])
        s.fill(3, 5, 1, 3, iron[3])
        s.fill(2, 2, 1, 2, iron[2]); s.fill(7, 2, 1, 2, iron[1])
        s.fill(4, 13, 2, 1, iron[2])
        return s.outlined()
    }()

    static let ruins: [Sprite] = (0..<6).map { v in
        var rng = RNG(seed: UInt64(v + 300))
        let r = Pal.ramp("knNsS")
        var s = Sprite(width: 18, height: 32)
        if v < 3 {
            // A broken column.
            let top = [4, 12, 18][v]
            for x in 4..<14 {
                let jag = top + (x * 7 + v * 5) % 4
                for y in jag..<28 { s[x, y] = x < 6 ? r[4] : x < 9 ? r[3] : x < 12 ? r[2] : r[1] }
                s[x, jag] = r[4]
                if x % 3 == 0 { for y in (jag + 2)..<27 { s[x, y] = r[x < 9 ? 2 : 1] } }
            }
            s.fill(2, 27, 14, 4, r[2]); s.fill(2, 27, 14, 1, r[4]); s.fill(12, 28, 4, 3, r[1])
        } else {
            // A leaning marker stone, round, square or pointed.
            for y in 12..<31 {
                let up = 30 - y, lean = v == 4 ? up / 7 : 0
                let half = v == 3 ? (up > 14 ? 18 - up + 1 : 5) : v == 4 ? (up > 16 ? 4 : 5) : max(1, 7 - up / 3)
                for x in (9 - half + lean)..<(9 + half + lean) {
                    let t = x - (9 - half + lean)
                    s[x, y] = t < 1 ? r[4] : t < half ? r[3] : t < half * 2 - 2 ? r[2] : r[1]
                }
            }
            for (x, y) in [(8, 18), (9, 18), (8, 20), (9, 20), (10, 20), (8, 22), (9, 22)] where s[x, y] != 0 { s[x, y] = r[1] }
        }
        let moss = Pal.ramp("Gh")
        for _ in 0..<16 {
            let x = rng.int(3..<15), y = rng.int(17..<31)
            if s[x, y] != 0 { s[x, y] = moss[rng.int(0..<2)]; if s[x + 1, y] != 0 { s[x + 1, y] = moss[0] } }
        }
        return s.outlined()
    }
}
