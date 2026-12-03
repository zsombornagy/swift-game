/// Paints terrain per pixel instead of stamping tiles. Tile boundaries are
/// blended and warped by noise, so coastlines and paths look hand-drawn.
/// Work is done lazily in chunks. Those seen last are kept.
struct GroundPainter {
    static let chunk = 128
    /// Twice as many as the largest view can touch. Each is 32 KB.
    private static let kept = 64
    private struct Chunk { var pixels: [UInt8], depth: [UInt8], used: Int }
    private let noise: Noise
    private var cache: [Tile: Chunk] = [:]
    private var frame = 0
    private var lastView = (x: 0, y: 0)
    private let floors = Biome.allCases.map { ShrineArt($0) }
    /// Distance from land for every water pixel in the last view drawn, 0 on land.
    private(set) var depth: [UInt8] = []

    init(seed: UInt64) {
        noise = Noise(seed: seed ^ 0xABCD_1234)
    }

    mutating func draw(_ world: World, into canvas: inout Canvas, camX: Int, camY: Int) {
        // Beyond the edge of the map there is only open sea.
        let sea = UInt8(Water.maxDepth)
        if depth.count != canvas.pixels.count { depth = [UInt8](repeating: sea, count: canvas.pixels.count) }
        depth.withUnsafeMutableBufferPointer { $0.update(repeating: sea) }
        let s = Self.chunk
        let cx0 = Int((Float(camX) / Float(s)).rounded(.down)), cx1 = (camX + canvas.width - 1) / s
        let cy0 = Int((Float(camY) / Float(s)).rounded(.down)), cy1 = (camY + canvas.height - 1) / s
        for cy in cy0...max(cy0, cy1) {
            for cx in cx0...max(cx0, cx1) {
                let at = Tile(cx, cy)
                guard onMap(world, at) else { continue }
                prepare(world, at)
                let chunk = cache[at]!
                let ox = cx * s - camX, oy = cy * s - camY
                let x0 = max(0, -ox), x1 = min(s, canvas.width - ox)
                for y in max(0, -oy)..<min(s, canvas.height - oy) {
                    let dst = (y + oy) * canvas.width + ox
                    guard x0 < x1 else { continue }
                    for x in x0..<x1 {
                        canvas.pixels[dst + x] = chunk.pixels[y * s + x]
                        depth[dst + x] = chunk.depth[y * s + x]
                    }
                }
            }
        }
        paintAhead(world, camX, camY, canvas)
        if cache.count > Self.kept {
            let oldest = cache.values.map { $0.used }.sorted()[cache.count - Self.kept]
            cache = cache.filter { $0.value.used >= oldest }
        }
    }

    private func onMap(_ w: World, _ c: Tile) -> Bool {
        let n = w.size * tileSize / Self.chunk
        return c.x >= 0 && c.y >= 0 && c.x < n && c.y < n
    }

    private mutating func prepare(_ w: World, _ c: Tile) {
        if cache[c] == nil { cache[c] = paint(w, c.x * Self.chunk, c.y * Self.chunk) }
        cache[c]!.used = frame
    }

    /// One chunk a frame, on the side the view is moving toward. Otherwise a
    /// whole row of them comes into view at once, and that frame is late.
    private mutating func paintAhead(_ w: World, _ x: Int, _ y: Int, _ canvas: Canvas) {
        frame += 1
        let s = Self.chunk, dx = (x - lastView.x).signum(), dy = (y - lastView.y).signum()
        lastView = (x, y)
        guard dx != 0 || dy != 0 else { return }
        let shift = s / 2, left = (x + dx * shift) / s, right = (x + dx * shift + canvas.width - 1) / s
        let top = (y + dy * shift) / s, bottom = (y + dy * shift + canvas.height - 1) / s
        guard left <= right, top <= bottom else { return }
        for cy in top...bottom {
            for cx in left...right where onMap(w, Tile(cx, cy)) && cache[Tile(cx, cy)] == nil { return prepare(w, Tile(cx, cy)) }
        }
    }

    /// Terrain at a world pixel, after warping and corner rounding.
    func kind(_ w: World, _ x: Int, _ y: Int) -> Ground {
        let t = Tile(x >> 4, y >> 4)
        let here = w.ground(t)
        if here == .stone, let s = w.shrines.first(where: { $0.center.distance(to: t) < 10 }) {
            // The floor is round. Outside the wall, the land takes over again.
            let d = Vec2(Float(x) + 0.5, Float(y) + 0.5) - s.center.center
            if d.length < Shrine.wallOuter - 3 { return .stone }
            return Shrine.inGap(d, gate: s.gate) ? .path : s.biome.ground
        }
        if here == .stone || here == .plank { return here }
        // Deep inside one kind of ground there is no boundary to bend.
        if (-1...1).allSatisfy({ dy in (-1...1).allSatisfy { w.ground(Tile(t.x + $0, t.y + dy)) == here } }) { return here }
        let fx = Float(x), fy = Float(y)
        let wx = fx + (noise.value(fx * 0.11, fy * 0.11) - 0.5) * 9
        let wy = fy + (noise.value(fx * 0.11 + 80, fy * 0.11 + 31) - 0.5) * 9
        // Vote between the four nearest tile centres, weighted bilinearly.
        let gx = wx / 16 - 0.5, gy = wy / 16 - 0.5
        let ix = Int(gx.rounded(.down)), iy = Int(gy.rounded(.down))
        let tx = gx - Float(ix), ty = gy - Float(iy)
        var best = here, bestWeight: Float = -1
        let corners = (below(w, Tile(ix, iy)), below(w, Tile(ix + 1, iy)), below(w, Tile(ix, iy + 1)), below(w, Tile(ix + 1, iy + 1)))
        let weights = ((1 - tx) * (1 - ty), tx * (1 - ty), (1 - tx) * ty, tx * ty)
        func consider(_ g: Ground) {
            var sum: Float = 0
            if corners.0 == g { sum += weights.0 }
            if corners.1 == g { sum += weights.1 }
            if corners.2 == g { sum += weights.2 }
            if corners.3 == g { sum += weights.3 }
            if sum > bestWeight { bestWeight = sum; best = g }
        }
        consider(corners.0)
        if corners.1 != corners.0 { consider(corners.1) }
        if corners.2 != corners.0 { consider(corners.2) }
        if corners.3 != corners.0 { consider(corners.3) }
        // Man-made ground keeps its own crisp tiles; spill-over reads as dirt.
        if best == .stone { return here }
        return best
    }

    /// The ground, or what a bridge there stands on.
    private func below(_ w: World, _ t: Tile) -> Ground {
        let g = w.ground(t)
        guard g == .plank else { return g }
        return t.neighbors.contains { w.ground($0) == .water } ? .water : .path
    }

    private struct Style {
        let base, dark, light, deep, shade: UInt8
        init(_ s: String, _ mid: Character) {
            let r = Pal.ramp(s)
            dark = r[0]; base = r[1]; light = r[2]; deep = r[3]; shade = Pal.index(mid)
        }
    }
    private static let styles: [Style] = [
        Style("1001", "0"), Style("tjJB", "j"), Style("hwHG", "2"), Style("aAeb", "3"), Style("MqQm", "4"), Style("XZWx", "5"),
        Style("BtTb", "6"), Style("NsSn", "N"), Style("bBtd", "B"),
    ]

    private func paint(_ w: World, _ ox: Int, _ oy: Int) -> Chunk {
        let s = Self.chunk, pad = Water.maxDepth + 1, n = s + pad * 2
        var kinds = [Ground](repeating: .water, count: n * n)
        for y in 0..<n { for x in 0..<n { kinds[y * n + x] = kind(w, ox + x - pad, oy + y - pad) } }

        let bridges = w.bridges.filter { b in
            let x = b.tile.x * 16 - ox, y = b.tile.y * 16 - oy
            return x < s && y < s && x + b.columns * 16 > 0 && y + b.rows * 16 + BridgeArt.edgeRows > 0
        }
        let shore = Self.distanceToLand(kinds, n)
        var out = [UInt8](repeating: 0, count: s * s), depth = out
        for y in 0..<s {
            for x in 0..<s {
                let i = (y + pad) * n + x + pad
                let g = kinds[i]
                let wx = ox + x, wy = oy + y
                let st = Self.styles[Int(g.rawValue)]
                let h = noise.hash(wx, wy)
                var c = st.base
                if g == .path || g == .sand || g == .stone || g == .snow, let blade = fringe(kinds, i, n, wx, wy) {
                    out[y * s + x] = blade
                    continue
                }

                switch g {
                case .water:
                    c = Pal.water
                    // Land above casts a bank; the renderer adds foam below it.
                    var bank = 0
                    for k in 1...5 where kinds[i - k * n] != .water { bank = kinds[i - k * n] == .plank ? 0 : k; break }
                    if bank > 0 {
                        let land = kinds[i - bank * n]
                        let ls = Self.styles[Int(land.rawValue)]
                        c = bank <= 2 ? ls.deep : bank == 3 ? Pal.index("1") : c
                    }
                    if c == Pal.water { depth[y * s + x] = UInt8(clamp(shore[i] - (bank > 0 ? 3 : 0), 1, Water.maxDepth)) }
                case .stone:
                    let t = Tile(wx >> 4, wy >> 4)
                    if let s = w.shrines.firstIndex(where: { $0.center.distance(to: t) < 10 }) {
                        let middle = w.shrines[s].center.center
                        c = floors[w.shrines[s].biome.rawValue].paving(wx - Int(middle.x), wy - Int(middle.y))
                    }
                case .plank: break
                case .path:
                    c = surface(wx, wy, st, scale: 0.09, speckle: h)
                    c = pebble(wx, wy) ?? c
                    // A worn lip where the surrounding turf overhangs the dirt.
                    if kinds[i - n] != .path && kinds[i - n] != .stone || kinds[i - 2 * n] != .path && kinds[i - 2 * n] != .stone {
                        c = st.dark
                    }
                default:
                    c = surface(wx, wy, st, scale: 0.05, speckle: h)
                    c = detail(wx, wy, g) ?? tuft(wx, wy, g, st) ?? c
                    if Self.isGrass(g) { c = turf(wx, wy, st, under: c) }
                    if kinds[i + n] == .path || kinds[i + n] == .water { c = st.dark }
                }
                out[y * s + x] = c
            }
        }
        for b in bridges { paint(b, ox, oy, kinds, n, pad, &out, &depth) }
        return Chunk(pixels: out, depth: depth, used: frame)
    }

    /// The deck, and its side where there is water below.
    private func paint(_ b: Bridge, _ ox: Int, _ oy: Int, _ kinds: [Ground], _ n: Int, _ pad: Int, _ out: inout [UInt8], _ depth: inout [UInt8]) {
        let s = Self.chunk, left = b.tile.x * 16 - ox, top = b.tile.y * 16 - oy, wide = b.columns * 16, high = b.rows * 16
        for y in max(0, top)..<max(0, max(top, min(s, top + high + BridgeArt.edgeRows))) {
            for x in max(0, left)..<min(s, left + wide) {
                let px = x - left, py = y - top, i = y * s + x
                if py < high {
                    out[i] = BridgeArt.deck(b.land, b.eastWest ? px : py, b.eastWest ? py : px, length: b.length * 16, at: b.tile.x + b.tile.y)
                } else if b.eastWest, kinds[(y + pad) * n + x + pad] == .water {
                    out[i] = BridgeArt.edge(b.land, px, py - high)
                    depth[i] = 0
                }
            }
        }
    }

    /// Steps to the nearest dry pixel, in two sweeps over a square of side `n`.
    private static func distanceToLand(_ kinds: [Ground], _ n: Int) -> [Int] {
        // Waves pass under bridges.
        var d = kinds.map { $0 == .water || $0 == .plank ? 10 * Water.maxDepth : 0 }
        // Tenths of a pixel, so that diagonals come out about right.
        for y in 0..<n {
            for x in 0..<n where d[y * n + x] > 0 {
                let i = y * n + x
                if x > 0 { d[i] = min(d[i], d[i - 1] + 10) }
                if y > 0 { d[i] = min(d[i], d[i - n] + 10) }
                if x > 0 && y > 0 { d[i] = min(d[i], d[i - n - 1] + 14) }
                if x < n - 1 && y > 0 { d[i] = min(d[i], d[i - n + 1] + 14) }
            }
        }
        for y in (0..<n).reversed() {
            for x in (0..<n).reversed() where d[y * n + x] > 0 {
                let i = y * n + x
                if x < n - 1 { d[i] = min(d[i], d[i + 1] + 10) }
                if y < n - 1 { d[i] = min(d[i], d[i + n] + 10) }
                if x < n - 1 && y < n - 1 { d[i] = min(d[i], d[i + n + 1] + 14) }
                if x > 0 && y < n - 1 { d[i] = min(d[i], d[i + n - 1] + 14) }
            }
        }
        return d.map { $0 / 10 }
    }

    private func surface(_ x: Int, _ y: Int, _ st: Style, scale: Float, speckle: UInt32) -> UInt8 {
        // Broad patches of three tones. On grass every column is shifted a little,
        // so one tone meets the next in a fringe of blades, not a smooth line.
        let grassy = st.base == Self.styles[2].base || st.base == Self.styles[3].base || st.base == Self.styles[4].base
        let shift = grassy ? Int(noise.hash(x, y / 14 + 500) % 6) : 0
        let v = noise.fbm(Float(x) * scale, Float(y + shift) * scale * 1.3, octaves: 2)
        if speckle & 511 == 0 { return st.dark }
        if speckle & 511 == 1 { return st.light }
        return v > 0.63 ? st.light : v < 0.39 ? st.shade : st.base
    }

    /// Scattered stones on the paths.
    private func pebble(_ x: Int, _ y: Int) -> UInt8? {
        let h = noise.hash(x / 11 + 3000, y / 9)
        guard h % 7 == 0 else { return nil }
        let px = x % 11 - Int((h >> 8) % 6), py = y % 9 - Int((h >> 12) % 5)
        guard (0..<4).contains(px), (0..<3).contains(py) else { return nil }
        let c = Self.pebbleShape[py * 4 + px]
        return c == 0 ? nil : c
    }
    private static let pebbleShape = Pal.ramp(".sS.sSNN.BB.")

    /// Small things that grow or lie about, different on every kind of ground.
    private func detail(_ x: Int, _ y: Int, _ g: Ground) -> UInt8? {
        let cell = 17
        let h = noise.hash(x / cell + 9000, y / cell)
        // They come in drifts, not evenly spread.
        guard noise.value(Float(x / cell) * 0.35 + 60, Float(y / cell) * 0.35) > 0.46, h % 3 != 0 else { return nil }
        let px = x % cell - Int((h >> 6) % 10), py = y % cell - Int((h >> 11) % 11)
        guard (0..<7).contains(px), (0..<6).contains(py) else { return nil }
        let shapes = Self.details[Int(g.rawValue)]
        guard !shapes.isEmpty else { return nil }
        let c = shapes[Int((h >> 16) % UInt32(shapes.count))][px, py]
        return c == 0 ? nil : c
    }

    private static let details: [[Sprite]] = {
        func art(_ rows: String...) -> Sprite {
            var s = Sprite(width: 7, height: 6)
            for (y, row) in rows.enumerated() { for (x, c) in row.enumerated() { s[x, y] = Pal.index(c) } }
            return s
        }
        let clover = art(".hH.hh", "hHhGhHh", "GhG.GhG", "..hHh..", "..GhG..")
        let daisies = art(".W...", "WyW..W", ".W..WyW", ".h...W", ".....h")
        let stones = art(".ss...", "sSNn.ss", "NNn.sNn", ".....")
        let leaves = art("O....R.", "oO..RR.", "......", "..y...o", ".yy..oO")
        let acorns = art(".b..", ".t..b", ".B..t", "....B")
        let twig = art("b....b", ".bb.b", "..bBb", "....bbb")
        let puddle = art("..uUU..", ".UUUUUU", "UUccUUU", ".UUUUU.")
        let moss = art(".GhG..", "GhHhG.", ".GhhhG", "..GG..")
        let shell = art(".PW..", "PWPWP", ".PWP.", "..P..")
        let star = art("..O...", ".OOO..", "OOOOO.", ".O.O..")
        let ridges = art("..XXX..", "XX...XX", "......", ".XXXX..", "X....XX")
        let frost = art("..C..", ".iWi.", "CWWWC", ".iWi.", "..C..")
        return [[], [shell, star, stones, twig], [clover, clover, daisies, stones, twig], [leaves, leaves, acorns, twig, stones],
                [puddle, moss, moss, twig, stones], [ridges, ridges, ridges, frost, stones], [], [], []]
    }()

    private static func isGrass(_ g: Ground) -> Bool { g == .meadow || g == .autumn || g == .fen }

    /// Grass growing up over the edge of whatever lies behind it.
    private func fringe(_ kinds: [Ground], _ i: Int, _ n: Int, _ x: Int, _ y: Int) -> UInt8? {
        let h = noise.hash(x, 7700)
        let reach = [0, 2, 1, 4, 0, 3, 2, 5][Int(h % 8)]
        guard reach > 0 else { return nil }
        for k in 1...reach where Self.isGrass(kinds[i + k * n]) {
            let st = Self.styles[Int(kinds[i + k * n].rawValue)]
            return k == reach ? st.light : k * 2 > reach ? st.base : st.dark
        }
        return nil
    }

    /// Single short blades all over the turf, thicker in some places than others.
    private func turf(_ x: Int, _ y: Int, _ st: Style, under c: UInt8) -> UInt8 {
        guard c == st.base || c == st.light || c == st.shade else { return c }
        let row = y / 4, h = noise.hash(x + 4100, row)
        let thick = noise.value(Float(x) * 0.03 + 20, Float(y) * 0.045)
        guard Float(h % 1000) < 20 + thick * 105 else { return c }
        let top = Int(h >> 12) % 3, ly = y - row * 4
        guard ly >= top && ly < top + 2 else { return c }
        // One step lighter or darker than the patch it grows in.
        if h & 0x8000 != 0 { return c == st.shade ? st.base : st.light }
        return c == st.light ? st.base : c == st.base ? st.shade : st.dark
    }

    /// Small tufts on a jittered grid, gathered in drifts.
    private func tuft(_ x: Int, _ y: Int, _ g: Ground, _ st: Style) -> UInt8? {
        let grassy = Self.isGrass(g)
        let cw = grassy ? 11 : 12, ch = grassy ? 9 : 12
        let cx = x / cw, cy = y / ch
        let h = noise.hash(cx + 7000, cy)
        let lush = grassy ? noise.value(Float(cx) * 0.21 + 33, Float(cy) * 0.21) * 1.1 - 0.12 : 0.35
        guard Float(h % 256) / 256 < lush else { return nil }
        let px = x - cx * cw - Int((h >> 8) % 5), py = y - cy * ch - Int((h >> 12) % 5)
        guard px >= 0, py >= 0, px < 7, py < 5 else { return nil }
        let shapes = grassy ? Self.tufts : Self.drifts
        switch shapes[Int((h >> 16) % UInt32(shapes.count))][py * 7 + px] {
        case 1: return st.dark
        case 2: return st.light
        case 3: return st.shade
        default: return nil
        }
    }

    private static func marks(_ art: String) -> [UInt8] { art.utf8.map { $0 == 46 ? 0 : $0 - 48 } }
    private static let drifts: [[UInt8]] = [
        marks("........111....1..................."), marks(".11....1..11......................."),
    ]
    private static let tufts: [[UInt8]] = [
        marks("2.....2" + "12...21" + ".12.21." + "..1111." + "...11.."),
        marks("...2..." + ".2.1.2." + ".1.1.1." + "..111.." + "...1..."),
        marks("2..2..." + "1.12.2." + ".1111.." + "..11..." + "......."),
        marks("....2.." + "2..21.." + ".1.1.2." + ".11111." + "..333.."),
        marks("..2...." + ".21..2." + ".1.21.." + "..11..." + "......."),
        marks("......." + ".2...2." + "..1.1.." + "..111.." + "......."),
        marks("2......" + ".1..2.." + ".11.1.2" + "..1111." + "...33.."),
    ]
}
