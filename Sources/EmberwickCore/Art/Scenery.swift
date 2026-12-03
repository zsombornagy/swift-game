/// Procedurally drawn props. Shapes are lit from the top left and shaded
/// with a hand-picked color ramp, dark to light.
enum Scenery {
    static let stump = skin("stump", Sprite("""
    ...KKKKKKKK...
    ..KTTtttTTBK..
    .KTtBBBBBtTBK.
    .KTtBTTTBtTBK.
    .KBTtBBBtTBbK.
    .KbBBTTTBBbdK.
    .KbBbBBbBbbdK.
    .KbBbBbbBbddK.
    KbbBbbBbbdbddK
    .KKKKKKKKKKKK.
    """))

    static let chest = skin("chest", Sprite("""
    ..KKKKKKKKKK..
    .KBttttttttbK.
    KBtBBBBBBBBbbK
    KBtBBBBBBBBbdK
    KOOOOOyyOOOOoK
    KKKKKKyYKKKKKK
    KBBBBKOOKBBbdK
    KBbbbbKKbbbbdK
    KBbbbbbbbbbbdK
    KOOOOOOOOOOOoK
    .KKKKKKKKKKKK.
    """))

    static let chestOpen = skin("chestOpen", Sprite("""
    .KKKKKKKKKKKK.
    KBddddddddddbK
    KBdKKKKKKKKdbK
    KBKKKKKKKKKKbK
    KOOOOOOOOOOOoK
    KKKKKKKKKKKKKK
    KBBBBKOOKBBbdK
    KBbbbbKKbbbbdK
    KBbbbbbbbbbbdK
    KOOOOOOOOOOOoK
    .KKKKKKKKKKKK.
    """))

    static let sign = skin("sign", Sprite("""
    .KKKKKKKKKKKK.
    KBttttttttttbK
    KtTKKTKKKTKTBK
    KtTTTTTTTTTTBK
    KtTKKKTKTKKTBK
    KBBBBBBBBBBBbK
    .KKKKKbBKKKKK.
    .....KbBK.....
    .....KbBK.....
    .....KbBK.....
    ......KK......
    """))

    static let clutter: [Sprite] = skin("clutter", ClutterKind.allCases.map { (kind: ClutterKind) -> Sprite in
        switch kind {
        case .barrel: barrel(lid: "BtT")
        case .blueBarrel: barrel(lid: "uUc")
        case .crate: crates(high: false)
        case .crates: crates(high: true)
        case .hay: hay()
        case .jars: jars()
        }
    })

    private static func barrel(lid: String) -> Sprite {
        var s = Sprite(width: 14, height: 18)
        let w = Pal.ramp("dbBt"), l = Pal.ramp(lid)
        for y in 3..<17 {
            let half = y < 5 || y > 14 ? 5 : 6
            for x in (7 - half)..<(7 + half) {
                let t = x - (7 - half)
                s[x, y] = y == 6 || y == 13 ? Pal.index(t < 3 ? "s" : "n") : t < 2 ? w[3] : t < 5 ? w[2] : t < 9 ? w[1] : w[0]
            }
        }
        s.fill(3, 1, 8, 4, l[1]); s.fill(2, 2, 10, 2, l[1]); s.fill(3, 1, 6, 1, l[2]); s.fill(3, 4, 8, 1, l[0])
        return s.outlined()
    }

    private static func crates(high: Bool) -> Sprite {
        var s = Sprite(width: 18, height: 28)
        let w = Pal.ramp("dbBtT")
        func crate(_ x: Int, _ y: Int, _ n: Int) {
            s.fill(x, y, n, 3, w[4]); s.fill(x, y + 3, n, n - 2, w[2])
            s.fill(x, y + 3, n, 1, w[3]); s.fill(x, y + n, n, 1, w[1])
            s.fill(x, y + 3, 1, n - 2, w[3]); s.fill(x + n - 1, y + 3, 1, n - 2, w[0])
            for k in 1..<(n - 3) { s[x + k + 1, y + 3 + k] = w[1] }
        }
        crate(3, 14, 12)
        if high { crate(5, 5, 9) }
        return s.outlined()
    }

    private static func hay() -> Sprite {
        var s = Sprite(width: 20, height: 18)
        var rng = RNG(seed: 91)
        blobs(&s, [(6, 11, 5), (14, 11, 5), (10, 8, 6)], ramp: "BteyY", rng: &rng)
        for _ in 0..<26 {
            let x = rng.int(2..<18), y = rng.int(3..<16)
            if s[x, y] != 0 && s[x + 1, y + 1] != 0 { s[x, y] = Pal.index("B"); s[x + 1, y + 1] = Pal.index("t") }
        }
        return s.outlined()
    }

    private static func jars() -> Sprite {
        var s = Sprite(width: 18, height: 15)
        for (cx, base, r, ramp) in [(5, 12, 4, "boP"), (12, 13, 4, "UcC")] {
            let c = Pal.ramp(ramp)
            for y in -r...r { for x in -r...r where x * x + y * y <= r * r { s[cx + x, base - r + y] = x < -1 ? c[2] : x < 2 ? c[1] : c[0] } }
            s.fill(cx - 2, base - 2 * r - 1, 4, 2, c[1]); s.fill(cx - 1, base - 2 * r - 1, 2, 1, Pal.ink)
        }
        return s.outlined()
    }

    /// Things that glow in the dark: lantern flowers, smouldering stumps, fungi and crystals.
    static let embers: [Biome: Sprite] = skin("embers", {
        var out: [Biome: Sprite] = [:]
        out[.meadow] = shining(Sprite("""
        ....KK......
        ...KyyK..KK.
        ..KyYYyKKyyK
        ..KOyyOKyYyK
        ...KOOKKOyOK
        ....KhK.KOK.
        .KK..hK.KhK.
        KyyK.KhKhK..
        KOyOK.KhK...
        .KOK.KKhKK..
        ..KhKhhhhhK.
        ...KGhGGhGK.
        ....KKKKKK..
        """), "yYO")
        out[.autumn] = shining(Sprite("""
        ..K......K....
        .KdK.K..KdK...
        .KdkKdKKkdK...
        .KdkdddkddKK..
        .KkdoddkdokdK.
        .KddOokdoOddK.
        .KkdyOodOyokK.
        .KdoYyOdyYOdK.
        .KdoyYOoYyOdK.
        KddkoOokoOkddK
        KkddkdddkddkdK
        .KKKKKKKKKKKK.
        """), "oOyY")
        out[.fen] = shining(Sprite("""
        ......KKKK....
        ....KKCCCCKK..
        ...KCiiCCiCCK.
        ..KCiWiCCiiCcK
        ..KccCCCCCCccK
        .KKKKKsSsKKKK.
        KCiiCKKSsK....
        KcCCcKKSsK.KK.
        .KKSKK.SsKKCiK
        ..KSK.KSsKKccK
        ..KSsKKSsK.KSK
        ...KKsSSsKKSK.
        ....KKKKKKKK..
        """), "CicW")
        out[.snow] = shining(Sprite("""
        ......KK......
        .....KiWK.....
        .....KiCK..KK.
        ....KiWCcKKiWK
        ....KiWCcKKiCK
        .KK.KiCCcKiWcK
        KiWKKiWCcKiCcK
        KiCKKiCCcKiCUK
        KiCcKiWCUKCcUK
        KCCcKiCCUKCcUK
        .KCcUCCcUUcUK.
        .KXXWWXXWWXXK.
        ..KKKKKKKKKK..
        """), "iCW")
        return out
    }())

    static let litter: [Biome: [Sprite]] = {
        let log = skin("litter.log", Sprite("""
        ..KKKKKKKKKKKK..
        .KTtKBBtBBBBBbK.
        KTBTtKBBbBBbBbdK
        KtTBtKbbbbbbbddK
        .KttKbddbdddddK.
        ..KKKKKKKKKKKK..
        """))
        let fern = skin("litter.fern", Sprite("""
        ...h....h...
        .h..h..h..h.
        hHh.hHHh.hHh
        .hHhHhhHhHh.
        ...hHhhHh...
        .hhHhGGhHhh.
        hHh..GG..hHh
        """))
        var pebbles: [Biome: [Sprite]] = [:]
        for b in Biome.allCases { pebbles[b] = [Self.pebbles(b, 0), Self.pebbles(b, 1)] }
        pebbles = skin("litter.pebbles", pebbles)
        let dry = Remap("hHG", "AeB"), dull = Remap("hHG", "qQm"), frosted = Remap("BtTbd", "BtWbd")
        return [.meadow: [fern, log, pebbles[.meadow]![0], fern, mushrooms[.meadow]![0], pebbles[.meadow]![1], mushrooms[.meadow]![1]],
                .autumn: [recolor(fern, dry), log, mushrooms[.autumn]![0], pebbles[.autumn]![0], mushrooms[.autumn]![1], pebbles[.autumn]![1]],
                .fen: [recolor(fern, dull), recolor(log, Remap("BtTbd", "MqQmm")), mushrooms[.fen]![0], pebbles[.fen]![0], pebbles[.fen]![1]],
                .snow: [recolor(log, frosted), pebbles[.snow]![0], pebbles[.snow]![1]]]
    }()

    static let floes: [Sprite] = skin("floes", (0..<3).map { (v: Int) -> Sprite in
        var s = Sprite(width: 18, height: 12)
        let noise = Noise(seed: UInt64(v + 77))
        for y in 0..<10 {
            for x in 0..<18 {
                let nx = (Float(x) - 8.5) / (8.5 - Float(v) * 1.5), ny = (Float(y) - 4.5) / (4.8 - Float(v) * 0.6)
                let chipped: Float = (noise.cell(x / 3, y / 2) - 0.5) * 0.5
                guard abs(nx) + abs(ny) * 0.8 + chipped < 1 else { continue }
                s[x, y] = Pal.index(ny < -0.2 ? "W" : "Z")
                for k in 1...2 where s[x, y + k] == 0 { s[x, y + k] = Pal.index(k == 1 ? "x" : "c") }
            }
        }
        return s
    })

    static func blobs(_ s: inout Sprite, _ discs: [(Int, Int, Int)], ramp: String, rng: inout RNG) {
        let colors = Pal.ramp(ramp)
        let noise = Noise(seed: rng.next())
        for y in 0..<s.height {
            for x in 0..<s.width {
                var light: Float = -1
                for (cx, cy, r) in discs {
                    let nx = (Float(x) + 0.5 - Float(cx)) / Float(r), ny = (Float(y) + 0.5 - Float(cy)) / Float(r)
                    let d = nx * nx + ny * ny + (noise.cell(x / 2 + cx, y / 2) - 0.5) * 0.25
                    guard d < 1 else { continue }
                    let nz = max(0, 1 - nx * nx - ny * ny).squareRoot()
                    light = max(light, (-nx * 0.5 - ny * 0.65 + nz * 0.55) * 0.5 + 0.42)
                }
                guard light >= 0 else { continue }
                // Clumps of leaves, 3x2 pixels each, rather than per-pixel noise.
                let clump = noise.cell((x + (y / 2 & 1) * 2) / 3 + 50, y / 2) - 0.5
                let v = light + clump * 0.28
                s[x, y] = colors[clamp(Int(v * Float(colors.count)), 0, colors.count - 1)]
            }
        }
    }

    /// Marks colors that shine by themselves.
    static func shining(_ s: Sprite, _ colors: String) -> Sprite {
        let set = Pal.ramp(colors)
        return Sprite(width: s.width, height: s.height, pixels: s.pixels.map { set.contains($0) ? $0 | Pal.glowBit : $0 })
    }

    static func recolor(_ s: Sprite, _ r: Remap) -> Sprite {
        Sprite(width: s.width, height: s.height, pixels: s.pixels.map { r.map[Int($0)] })
    }
}
