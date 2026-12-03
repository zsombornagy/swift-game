/// What people have made and left standing around. Everything stands at the origin of the mesh's pose.
extension Mesh {
    mutating func lamp() {
        post(0, 0, from: -2, to: 2, 2.8, 2, sides: 9, Paint("n"))
        post(0, 0, from: 2, to: 20, 1.3, 1.1, sides: 9, Paint("b"))
        post(0, 0, from: 19, to: 23, 1.4, 2.8, sides: 9, Paint("n"), top: Paint("K"))
        for k in 0..<3 {
            let a = Float(k) * 2.1 + 0.4
            beam(V3(sin(a) * 2.4, 22, cos(a) * 2.4), V3(sin(a) * 3.3, 26, cos(a) * 3.3), 0.5, 0.35, sides: 3, Paint("n"))
        }
    }

    mutating func brazier() {
        for k in 0..<3 {
            let a = Float(k) * 2.1
            beam(V3(sin(a) * 5.5, -1, cos(a) * 5.5), V3(sin(a + 2.6) * 2.6, 8, cos(a + 2.6) * 2.6), 0.8, 0.8, Paint("n"))
        }
        post(0, 0, from: 6, to: 10.5, 4, 6.8, sides: 12, Paint("N"), top: Paint("d"))
        post(0, 0, from: 10, to: 11, 5.2, 4, sides: 12, Paint("o"), top: Paint("O"))
    }

    mutating func signpost() {
        post(0, 0, from: -2, to: 10, 1.2, 1, sides: 8, Paint("b"))
        box(V3(-7.5, 7, -0.2), V3(7.5, 14, 1.4), Paint("B"), top: Paint("t"))
        for y in [Float(9), 11.6] { box(V3(-5, y, 1.3), V3(4 - (y - 9), y + 0.9, 1.6), Paint("d")) }
    }

    /// A closed lid lies at 0, and one thrown open at 1.
    mutating func chest(open: Float) {
        box(V3(-6, -1, -4.5), V3(6, 5.5, 4.5), Paint("B"), top: Paint("K"))
        for x in [Float(-6.2), 4.6] { box(V3(x, -1, -4.7), V3(x + 1.6, 5.6, 4.7), Paint("n")) }
        if open > 0.5 { glow = 0.5; box(V3(-4.5, 5, -3.2), V3(4.5, 5.7, 3.2), Paint("O"), top: Paint("y")); glow = 0 }
        let was = pose
        pose = pose.moved(0, 5.5, -4.5).pitched(-open * 1.9)
        prism([V3(0, 0, 0), V3(9, 0, 0), V3(9, 2.4, 0), V3(6.8, 4.2, 0), V3(2.2, 4.2, 0), V3(0, 2.4, 0)].map { V3($0.x, $0.y, 0) }, turnedFrom: -6, to: 6, Paint("t"))
        pose = pose.moved(0, 0, 9)
        box(V3(-1.2, -1, -0.2), V3(1.2, 1.6, 0.9), Paint("y"))
        pose = was
    }

    /// Like `prism`, but the outline is seen from the side: its x runs along z.
    mutating func prism(_ outline: [V3], turnedFrom x0: Float, to x1: Float, _ paint: Paint, ends: Paint? = nil) {
        let was = pose
        pose.x = was.z
        pose.z = was.x * -1
        prism(outline, from: -x1, to: -x0, paint, ends: ends)
        pose = was
    }

    /// Barrels, crates, hay and jars.
    mutating func clutter(_ p: Prop) {
        let was = pose
        pose = pose.turned(Float(p.look >> 4 & 15) * 0.05 - 0.4)
        switch p.clutter {
        case .barrel, .blueBarrel:
            post(0, 0, from: -1, to: 6, 4.4, 5.6, sides: 14, Paint("B"))
            post(0, 0, from: 6, to: 12.5, 5.6, 4.6, sides: 14, Paint("B"), top: Paint(p.clutter == .barrel ? "t" : "c"))
            for y in [Float(2.4), 9.4] { post(0, 0, from: y, to: y + 1.2, 5.5, 5.6, sides: 14, Paint("n")) }
        case .crate, .crates:
            crate(V3(0, 4, 0), 5)
            if p.clutter == .crates { pose = pose.turned(0.5); crate(V3(0, 12.5, 0), 3.6) }
        case .hay:
            beam(V3(-6, 5, 0), V3(6, 5, 0), 5.6, 5.6, sides: 14, Paint("e"))
            for x in [Float(-3), 3] { beam(V3(x - 0.4, 5, 0), V3(x + 0.4, 5, 0), 5.9, 5.9, sides: 14, Paint("a")) }
        case .jars:
            for (x, z, k) in [(Float(-3), Float(0), Float(1)), (4, 2, 0.75), (2, -4, 0.8)] {
                post(x, z, from: -1, to: 4 * k, 2.6 * k, 3.8 * k, sides: 10, Paint("A"))
                post(x, z, from: 4 * k, to: 8 * k, 3.8 * k, 1.7 * k, sides: 10, Paint("3"))
                post(x, z, from: 8 * k, to: 9.4 * k, 1.8 * k, 2.2 * k, sides: 10, Paint("e"), top: Paint("d"))
            }
        }
        pose = was
    }

    private mutating func crate(_ c: V3, _ h: Float) {
        block(c, V3(h - 0.5, h - 0.5, h - 0.5), Paint("B"))
        for s in [Float(-1), 1] {
            for t in [Float(-1), 1] {
                block(c + V3(s * (h - 0.6), 0, t * (h - 0.6)), V3(0.7, h, 0.7), Paint("t"))
                block(c + V3(0, s * (h - 0.6), t * (h - 0.6)), V3(h, 0.7, 0.7), Paint("t"))
                block(c + V3(s * (h - 0.6), t * (h - 0.6), 0), V3(0.7, 0.7, h), Paint("t"))
            }
        }
    }

    mutating func ruin(_ p: Prop) {
        let v = p.look % 6, was = pose
        pose = pose.turned(Float(p.look % 63) / 100 - 0.3)
        if v < 4 {
            let high: Float = [34, 22, 12, 27][v]
            box(V3(-7, -1, -5.5), V3(7, 3, 5.5), Paint("N"), top: Paint("s"))
            post(0, 0, from: 3, to: high, 4.8, 4.4, sides: 12, Paint("s"), top: Paint("N"))
            // Broken off at a slant.
            for k in 0..<3 { let a = Float(k) * 2.1 + Float(v); block(V3(sin(a) * 2.5, high + 0.8, cos(a) * 2.5), V3(1.5, 1.4 + Float(k), 1.5), Paint("S")) }
            block(V3(8, 0.7, 5), V3(2.6, 2, 2), Paint("N"))
        } else {
            box(V3(-6, -1, -2.5), V3(6, 15, 2.5), Paint("N"), top: Paint("s"), taper: 0.6)
            prism([V3(-5.4, 15, 0), V3(5.4, 15, 0), V3(0, 21, 0)], from: -1.9, to: 1.9, Paint("s"))
            box(V3(-2.5, 5, 2), V3(2.5, 6, 2.9), Paint("n"))
            box(V3(-0.6, 4, 2), V3(0.6, 11, 2.9), Paint("n"))
        }
        // Moss.
        blob(V3(-5, 2, 4), V3(3, 1.6, 2.2), Paint.ramp(p.biome == .snow ? "XW" : "hw"), seed: v, lumps: 0.25, detail: 2)
        pose = was
    }

    mutating func altar(_ b: Biome) {
        let c = Paint.ramp(b == .autumn ? "789J" : b == .fen ? "zmDs" : "ExXZ"), inlay = Paint(b == .autumn ? "O" : b == .fen ? "l" : "C")
        post(0, 0, from: -1, to: 3, 12, 11, sides: 8, c[1], top: c[2], spin: .pi / 8)
        post(0, 0, from: 3, to: 13, 8, 7.4, sides: 8, c[2], spin: .pi / 8)
        glow = 0.6
        for k in 0..<8 {
            let was = pose
            pose = pose.turned(Float(k) * .pi / 4)
            block(V3(0, 8, 7.3), V3(1.2, 2.2, 0.35), inlay)
            pose = was
        }
        glow = 0
        post(0, 0, from: 13, to: 16, 8, 12, sides: 8, c[2], spin: .pi / 8)
        post(0, 0, from: 16, to: 18.5, 12, 12, sides: 8, c[3], top: c[3], spin: .pi / 8)
        post(0, 0, from: 18, to: 18.7, 8.6, 8.2, sides: 8, c[0], top: Paint("K").mixed(inlay, 0.25), spin: .pi / 8)
    }

    /// The one everything is about. The flame belongs at a height of 43.
    mutating func greatLantern() {
        box(V3(-17, -1, -11), V3(17, 4, 8), Paint("N"), top: Paint("s"))
        box(V3(-12, 4, -8), V3(12, 8, 6), Paint("s"), top: Paint("S"))
        post(0, -1, from: 8, to: 11, 7.5, 5.4, sides: 8, Paint("s"))
        post(0, -1, from: 11, to: 32, 4.8, 4.3, sides: 8, Paint("S"))
        post(0, -1, from: 32, to: 35, 4.4, 8, sides: 8, Paint("s"), top: Paint("N"))
        box(V3(-8.5, 35, -9.5), V3(8.5, 37, 7.5), Paint("o"), top: Paint("d"))
        for x in [Float(-7.6), 6.2] { for z in [Float(-8.6), 5.2] { box(V3(x, 37, z), V3(x + 1.4, 50, z + 1.4), Paint("K").mixed(Paint("n"), 0.4)) } }
        box(V3(-8.8, 50, -9.8), V3(8.8, 52, 7.8), Paint("o"), top: Paint("O"))
        post(0, -1, from: 52, to: 60, 11, 2.2, sides: 4, Paint("O"), top: Paint("y"), spin: .pi / 4)
        post(0, -1, from: 60, to: 64, 1.6, 0.2, sides: 5, Paint("y"))
    }

    mutating func thorn(_ grown: Float, _ seed: Int) {
        let was = pose
        pose = pose.moved(0, (grown - 1) * 20, 0)
        for k in 0..<5 {
            let a = Float(k) * 1.26 + Float(seed), r: Float = 4.4, up: Float = 13 + Float((k + seed) % 3) * 3
            let foot = V3(sin(a) * r, -2, cos(a) * r), mid = V3(sin(a) * 5.6, up * 0.55, cos(a) * 5.6), tip = V3(sin(a + 1) * 3, up, cos(a + 1) * 3)
            beam(foot, mid, 1.6, 1.2, Paint("p"))
            beam(mid, tip, 1.2, 0.1, Paint("v"))
            beam(mid, mid + V3(sin(a) * 4, 2, cos(a) * 4), 0.7, 0.1, sides: 3, Paint("V"))
        }
        pose = was
    }

    // MARK: - Ruins

    /// Part of a wall that fills its tile.
    mutating func masonry(_ p: Prop) {
        let h = p.look, high: Float = [14, 16, 12, 15, 8, 14][h % 6], stone = Paint.ramp("nNsS")
        box(V3(-7.8, -3, -11.8), V3(7.8, high * 0.5, 3.8), stone[1], top: stone[1])
        box(V3(-7.4, high * 0.5, -11.4), V3(7.4, high, 3.4), stone[1].mixed(stone[2], 0.6), top: stone[2], taper: 0.5)
        if h & 64 != 0 { block(V3(Float(h >> 8 & 7) - 3.5, high + 1, Float(h >> 12 & 7) - 8), V3(3, 1.3, 2.6), stone[2], top: stone[3]) }
        if h & 128 != 0 { blob(V3(Float(h >> 9 & 7) - 4, high, -3), V3(5, 1.6, 4.4), Paint.ramp("hwH"), seed: h & 7, lumps: 0.25, detail: 2) }
    }

    private mutating func sign(_ lit: Float, _ dark: Paint, at: (Float, Float) -> (V3, V3, V3, V3)) {
        glow = lit
        for (j, row) in RuinArt.sign.enumerated() {
            for (i, mark) in row.utf8.enumerated() where mark == 35 {
                let q = at(Float(i - 2) * 2, Float(j - 2) * 2)
                quad(q.0, q.1, q.2, q.3, dark.mixed(Paint("Y"), lit))
            }
        }
        glow = 0
    }

    /// A stone to push, with its sign in front and on top.
    mutating func boulder(lit: Float) {
        let c = Paint.ramp("789jJ")
        box(V3(-7.2, -1, -11.2), V3(7.2, 2.5, 3.2), c[1])
        box(V3(-7, 2.5, -11), V3(7, 13, 3), c[2])
        box(V3(-7, 13, -11), V3(7, 15.5, 3), c[3], top: c[3], taper: 1.4)
        sign(lit, c[0]) { x, y in (V3(x - 1, 8 - y + 1, 3.2), V3(x - 1, 8 - y - 1, 3.2), V3(x + 1, 8 - y - 1, 3.2), V3(x + 1, 8 - y + 1, 3.2)) }
        sign(lit, c[0]) { x, y in (V3(x - 1, 15.7, y - 5), V3(x - 1, 15.7, y - 3), V3(x + 1, 15.7, y - 3), V3(x + 1, 15.7, y - 5)) }
    }

    /// The floor of a ruin, with the top left corner of the room at the origin.
    mutating func ruinFloor(_ p: StonePuzzle) {
        let noise = Noise(seed: 909), stone = Paint.ramp("nNsS")
        for y in 0...StonePuzzle.rows {
            for x in 0..<StonePuzzle.columns where y < StonePuzzle.rows || StonePuzzle.door.contains(x) {
                let t = Tile(p.corner.x + x, p.corner.y + y), h = Int(noise.hash(t.x, t.y) & 0xffffff), a = V3(Float(x) * 16, 0, Float(y) * 16)
                if p.plates.contains(t) {
                    box(a + V3(0.4, -2, 0.4), a + V3(15.6, 0.5, 15.6), stone[0], top: stone[1])
                    box(a + V3(1.6, 0, 1.6), a + V3(14.4, 0.8, 14.4), Paint("k"), top: Paint("k"))
                } else if h % 11 != 0 {
                    // Some have sunk a little, and moss has settled on them.
                    let lid = h >> 4 & 7 == 0 ? stone[1] : h >> 4 & 7 == 1 ? stone[2].mixed(Paint("w"), 0.45) : stone[2].mixed(stone[1], Float(h >> 8 & 3) * 0.15)
                    box(a + V3(0.6, -2, 0.6), a + V3(15.4, 0.4 + Float(h >> 12 & 3) * 0.16, 15.4), stone[0], top: lid)
                }
            }
        }
    }

    /// The sign on a plate, with the middle of the plate at the origin.
    mutating func plateSign(lit: Float) {
        sign(max(0.25, lit), Paint("O")) { x, y in (V3(x - 1, 1, y - 1), V3(x - 1, 1, y + 1), V3(x + 1, 1, y + 1), V3(x + 1, 1, y - 1)) }
    }

    // MARK: - Bridges

    /// With the first corner of its first tile at the origin, running along x.
    mutating func bridge(_ b: Bridge) {
        let wood: (Paint, Paint, Paint) = switch b.land {
        case .meadow: (Paint("B"), Paint("t"), Paint("b"))
        case .autumn: (Paint("8"), Paint("9"), Paint("7"))
        case .fen: (Paint("7").mixed(Paint("n"), 0.5), Paint("8").mixed(Paint("n"), 0.4), Paint("d"))
        case .snow: (Paint("8"), Paint("9"), Paint("b"))
        }
        let long = Float(b.length * tileSize), wide = Float(Bridge.width * tileSize)
        var x: Float = 0, k = 0
        while x < long - 1 {
            let h = Mesh.scatter(b.tile.x * 31 + k, b.tile.y), end = min(long, x + 4.6 + Float(h % 3))
            let over = Float(h >> 4 & 3) * 0.5, patch = h >> 8 & 7
            let board = b.land == .fen && patch == 0 ? Paint("M") : b.land == .snow && patch < 3 ? Paint("Z") : patch < 4 ? wood.0 : wood.0.mixed(wood.1, 0.5)
            box(V3(x + 0.25, -2.2, 0.4 - over), V3(end - 0.25, 0.4, wide - 0.4 + over), wood.2, top: board)
            x = end
            k += 1
        }
        for z in [Float(3), wide - 5] { box(V3(6, -5, z), V3(long - 6, -2, z + 2), wood.2) }
        let bay = Float(BridgeArt.bay), posts = b.length * tileSize / BridgeArt.bay
        for z in [Float(-0.6), wide + 0.6] {
            for i in 0...posts {
                let px = Float(i) * bay, wet = i > 0 && i < posts
                post(px, z, from: wet ? -30 : -4, to: 11, 2, 1.8, sides: 9, wood.2)
                post(px, z, from: 10.5, to: 13, 2.5, 2.2, sides: 9, wood.1, top: b.land == .snow ? Paint("W") : wood.1)
                guard i < posts else { continue }
                for y in [Float(5), 9.5] {
                    if b.land == .autumn {
                        // Rope, which sags.
                        for j in 0..<4 {
                            func sag(_ t: Float) -> V3 { V3(px + t * bay, y - 2.6 * 4 * t * (1 - t) + 1, z) }
                            beam(sag(Float(j) / 4), sag(Float(j + 1) / 4), 0.6, 0.6, sides: 4, Paint("e"))
                        }
                    } else {
                        box(V3(px, y - 0.9, z - 0.7), V3(px + bay, y + 0.9, z + 0.7), wood.0, top: b.land == .snow && y > 8 ? Paint("W") : wood.1)
                    }
                }
            }
        }
    }

    // MARK: - Shrines

    /// With its middle at the origin. The wall stands exactly where the game has it.
    mutating func shrine(_ s: Shrine) {
        let floor = Paint.ramp(s.biome == .autumn ? "789jJ" : s.biome == .fen ? "mzDDs" : "EExXZ")
        let top = Paint.ramp(s.biome == .autumn ? "k789" : s.biome == .fen ? "mzDD" : "UExX")
        let noise = Noise(seed: UInt64(s.biome.rawValue) * 97 + 5)
        func spot(_ a: Float, _ r: Float, _ y: Float) -> V3 { V3(cos(a) * r, y, sin(a) * r) }
        /// Part of a ring, as a slab.
        func slab(_ a: Float, _ b: Float, _ r0: Float, _ r1: Float, _ y0: Float, _ y1: Float, _ face: Paint, _ lid: Paint, sides: Bool = true) {
            let p = [spot(a, r0, y1), spot(b, r0, y1), spot(b, r1, y1), spot(a, r1, y1)]
            let q = [spot(a, r0, y0), spot(b, r0, y0), spot(b, r1, y0), spot(a, r1, y0)]
            quad(p[0], p[3], p[2], p[1], lid)
            guard sides else { return }
            for k in 0..<4 { quad(q[k], p[k], p[(k + 1) % 4], q[(k + 1) % 4], face) }
        }
        // The floor: one dark disc, and curved slabs on it.
        let n = 48
        for k in 0..<n {
            let a = Float(k) / Float(n) * 2 * .pi, b = Float(k + 1) / Float(n) * 2 * .pi
            triangle(V3(0, 0.15, 0), spot(b, 120, 0.15), spot(a, 120, 0.15), floor[0])
        }
        var r: Float = 27
        while r < 118 {
            if r >= 55 && r < 72 {
                for k in 0..<n {
                    let a = Float(k) / Float(n) * 2 * .pi, b = Float(k + 1) / Float(n) * 2 * .pi
                    slab(a, b, 56, 71, 0, 0.5, floor[1], floor[1], sides: false)
                }
                r = 72
                continue
            }
            let count = Int(((r + 7) * 2 * .pi / 21).rounded()), turn = noise.cell(Int(r), 1)
            for k in 0..<count {
                let each = 2 * .pi / Float(count), a = (Float(k) + turn) * each, gap = 0.7 / r
                let h = noise.hash(k + 40, Int(r)), m = spot(a + each / 2, r + 7, 0)
                let grown = noise.fbm(m.x * 0.045 + 70, m.z * 0.045, octaves: 2) + smoothstep(70, 108, r) * 0.16
                var lid = floor[h % 5 == 0 ? 1 : h % 5 == 1 ? 3 : 2]
                if grown > 0.64 {
                    if s.biome == .snow { lid = Paint("Z") } else if s.biome == .fen { lid = Paint("q") } else if h % 3 == 0 { lid = Paint("e") }
                }
                // Some have sunk a little.
                slab(a + gap, a + each - gap, r + 0.6, r + 13.4, 0, 0.5 + Float(h >> 8 & 3) * 0.16, floor[0], lid)
            }
            r += 14
        }
        post(0, 0, from: 0, to: 2, 27, 25.5, sides: 36, floor[1], top: floor[3])

        glassy = true
        // Blocks of the wall. Some have crumbled, as in the pixel art.
        let blocks = Int((2 * Float.pi * Shrine.wallMiddle / 15).rounded())
        for k in 0..<blocks {
            let each = 2 * Float.pi / Float(blocks), a = Float(k) * each - .pi, h = noise.hash(k, 9)
            let high: Float = h % 6 == 0 ? 10 : h % 6 == 1 ? 13 : 16
            let parts = 3
            for j in 0..<parts {
                let from = a + each * Float(j) / Float(parts), to = a + each * Float(j + 1) / Float(parts)
                if Shrine.inGap(Vec2(angle: (from + to) / 2, length: Shrine.wallMiddle), gate: s.gate) { continue }
                let face = top[1].mixed(top[2], h % 4 == 0 ? 0.6 : 0.15)
                slab(from, to, Shrine.wallInner, Shrine.wallOuter, -3, high - 3.5, face, face)
                slab(from, to, Shrine.wallInner - 1, Shrine.wallOuter + 1, high - 3.5, high, top[2], top[h % 4 == 0 ? 2 : 3])
            }
            let m = Vec2(angle: a + each / 2, length: Shrine.wallMiddle)
            guard !Shrine.inGap(m, gate: s.gate), noise.value(Float(k) * 0.4, 3) > 0.45 else { continue }
            let cover = Paint.ramp(s.biome == .snow ? "XW" : s.biome == .fen ? "Mq" : "oO")
            blob(V3(m.x, high + 0.3, m.y), V3(9.6, 2.4, 9.2), cover, seed: k, lumps: 0.25, detail: 2)
        }
        for (k, p) in ShrineArt.pillars(s.gate).enumerated() {
            let high = Float(ShrineArt.pillarHeight(k)), r = ShrineArt.pillarRadius
            post(p.x, p.y, from: -2, to: 4, r + 1, r + 1, sides: 16, top[2], top: top[3])
            post(p.x, p.y, from: 4, to: high - 4, r - 1.2, r - 1.8, sides: 16, top[2])
            post(p.x, p.y, from: high - 4, to: high, r - 0.5, r + 0.6, sides: 16, top[3], top: s.biome == .snow ? Paint("W") : top[3])
        }
    }

    /// The eight signs on the floor of a shrine.
    mutating func runes(_ b: Biome, lit: Int) {
        let c = PixelRenderer.shrineColors(b), carved = Paint(b == .fen ? "K" : b == .snow ? "u" : "k")
        for (k, rune) in ShrineArt.runes.enumerated() {
            let p = PixelRenderer.runeSpot(k), on = k < lit
            glow = on ? 1 : 0
            for (j, row) in rune.enumerated() {
                for (i, mark) in row.utf8.enumerated() where mark == 35 {
                    let x = p.x - 5 + Float(i) * 2, z = p.y - 5 + Float(j) * 2
                    quad(V3(x, 0.8, z), V3(x, 0.8, z + 2), V3(x + 2, 0.8, z + 2), V3(x + 2, 0.8, z), on ? Paint(index: c[j == 2 ? 2 : 1]) : carved)
                }
            }
        }
        glow = 0
    }
}
