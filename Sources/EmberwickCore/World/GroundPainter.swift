import Foundation

/// Paints terrain per pixel instead of stamping tiles. Tile boundaries are
/// blended and warped by noise, so coastlines and paths look hand-drawn.
/// Work is done lazily in chunks and cached.
struct GroundPainter {
    static let chunk = 128
    private static let perSide = World.size * tileSize / chunk
    private let noise: Noise
    private var cache: [[UInt8]?]

    init(seed: UInt64) {
        noise = Noise(seed: seed ^ 0xABCD_1234)
        cache = Array(repeating: nil, count: Self.perSide * Self.perSide)
    }

    mutating func draw(_ world: World, into canvas: inout Canvas, camX: Int, camY: Int) {
        let s = Self.chunk
        let cx0 = Int((Float(camX) / Float(s)).rounded(.down)), cx1 = (camX + canvas.width - 1) / s
        let cy0 = Int((Float(camY) / Float(s)).rounded(.down)), cy1 = (camY + canvas.height - 1) / s
        for cy in cy0...max(cy0, cy1) {
            for cx in cx0...max(cx0, cx1) {
                guard cx >= 0, cy >= 0, cx < Self.perSide, cy < Self.perSide else { continue }
                let k = cy * Self.perSide + cx
                if cache[k] == nil { cache[k] = paint(world, cx * s, cy * s) }
                let px = cache[k]!
                let ox = cx * s - camX, oy = cy * s - camY
                let x0 = max(0, -ox), x1 = min(s, canvas.width - ox)
                for y in max(0, -oy)..<min(s, canvas.height - oy) {
                    let dst = (y + oy) * canvas.width + ox
                    for x in x0..<x1 { canvas.pixels[dst + x] = px[y * s + x] }
                }
            }
        }
    }

    /// Terrain at a world pixel, after warping and corner rounding.
    func kind(_ w: World, _ x: Int, _ y: Int) -> Ground {
        let t = Tile(x >> 4, y >> 4)
        let here = w.ground(t)
        if here == .stone || here == .plank { return here }
        let fx = Float(x), fy = Float(y)
        let wx = fx + (noise.value(fx * 0.11, fy * 0.11) - 0.5) * 9
        let wy = fy + (noise.value(fx * 0.11 + 80, fy * 0.11 + 31) - 0.5) * 9
        // Vote between the four nearest tile centres, weighted bilinearly.
        let gx = wx / 16 - 0.5, gy = wy / 16 - 0.5
        let ix = Int(gx.rounded(.down)), iy = Int(gy.rounded(.down))
        let tx = gx - Float(ix), ty = gy - Float(iy)
        var best = here, bestWeight: Float = -1
        let corners = (w.ground(Tile(ix, iy)), w.ground(Tile(ix + 1, iy)), w.ground(Tile(ix, iy + 1)), w.ground(Tile(ix + 1, iy + 1)))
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
        if best == .plank { return here }
        return best
    }

    private struct Style {
        let base, dark, light, deep: UInt8
        init(_ s: String) { let r = Pal.ramp(s); dark = r[0]; base = r[1]; light = r[2]; deep = r[3] }
    }
    private static let styles: [Style] = [
        Style("1251"), Style("tjJB"), Style("hwHG"), Style("aAeb"), Style("MqQm"), Style("XZWx"),
        Style("BtTb"), Style("NsSn"), Style("bBtd"),
    ]

    private func paint(_ w: World, _ ox: Int, _ oy: Int) -> [UInt8] {
        let s = Self.chunk, pad = 6, n = s + pad * 2
        var kinds = [Ground](repeating: .water, count: n * n)
        for y in 0..<n { for x in 0..<n { kinds[y * n + x] = kind(w, ox + x - pad, oy + y - pad) } }

        var out = [UInt8](repeating: 0, count: s * s)
        for y in 0..<s {
            for x in 0..<s {
                let i = (y + pad) * n + x + pad
                let g = kinds[i]
                let wx = ox + x, wy = oy + y
                let st = Self.styles[Int(g.rawValue)]
                let h = noise.hash(wx, wy)
                var c = st.base

                switch g {
                case .water:
                    c = water(wx, wy)
                    // Land above casts a bank, then a thin line of foam.
                    var bank = 0
                    for k in 1...5 where kinds[i - k * n] != .water { bank = k; break }
                    if bank > 0 {
                        let land = kinds[i - bank * n]
                        let ls = Self.styles[Int(land.rawValue)]
                        c = bank <= 2 ? ls.deep : bank == 3 ? Pal.index("1") : (bank == 4 ? Pal.index("C") : c)
                    } else if kinds[i + n] != .water || kinds[i - 1] != .water || kinds[i + 1] != .water {
                        c = Pal.index("C")
                    }
                case .stone:
                    c = flagstone(wx, wy, st)
                case .plank:
                    let seam = wx & 7
                    c = seam == 0 ? st.deep : seam == 1 ? st.light : st.base
                    if noise.cell(wx >> 3, wy >> 1) > 0.82 { c = st.dark }
                    if kinds[i - n] == .water || kinds[i + n] == .water { c = st.deep }
                case .path:
                    c = surface(wx, wy, st, scale: 0.09, speckle: h)
                    // A worn lip where the surrounding turf overhangs the dirt.
                    if kinds[i - n] != .path && kinds[i - n] != .stone || kinds[i - 2 * n] != .path && kinds[i - 2 * n] != .stone {
                        c = st.dark
                    }
                default:
                    c = surface(wx, wy, st, scale: 0.05, speckle: h)
                    c = tuft(wx, wy, g, st) ?? c
                    if kinds[i + n] == .path || kinds[i + n] == .water { c = st.dark }
                }
                out[y * s + x] = c
            }
        }
        return out
    }

    private func surface(_ x: Int, _ y: Int, _ st: Style, scale: Float, speckle: UInt32) -> UInt8 {
        // Broad patches of two tones, with a dithered seam between them.
        let v = noise.fbm(Float(x) * scale, Float(y) * scale * 1.3, octaves: 2) + (bayer(x, y) - 0.5) * 0.05
        if speckle & 511 == 0 { return st.dark }
        if speckle & 511 == 1 { return st.light }
        return v > 0.6 ? st.light : st.base
    }

    /// Small grass marks on a jittered 12px grid.
    private func tuft(_ x: Int, _ y: Int, _ g: Ground, _ st: Style) -> UInt8? {
        let cell = 12
        let cx = x / cell, cy = y / cell
        let h = noise.hash(cx + 7000, cy)
        guard h % 5 < 2 else { return nil }
        let px = x - cx * cell - Int((h >> 8) % 7), py = y - cy * cell - Int((h >> 12) % 8)
        guard px >= 0, py >= 0, px < 5, py < 3 else { return nil }
        let shape: [UInt8] = g == .snow || g == .sand
            ? [0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0]
            : [1, 0, 0, 0, 2, 0, 1, 0, 2, 0, 0, 1, 1, 0, 0]
        switch shape[py * 5 + px] {
        case 1: return st.dark
        case 2: return st.light
        default: return nil
        }
    }

    private func water(_ x: Int, _ y: Int) -> UInt8 {
        let v = noise.fbm(Float(x) * 0.035, Float(y) * 0.07, octaves: 2)
        let contour = v * 26
        let f = contour - contour.rounded(.down)
        // Only thin ripple lines use the cycled colors; the body stays still.
        return f < 0.16 ? Pal.waterCycle[Int(contour) & 3] : Pal.index("0")
    }

    private func flagstone(_ x: Int, _ y: Int, _ st: Style) -> UInt8 {
        // Brick-offset slabs with bevels, cracks and the odd missing corner.
        let row = y >> 4, sx = x + (row & 1) * 8
        let lx = sx & 15, ly = y & 15
        let h = noise.hash(sx >> 4, row)
        if lx == 0 || ly == 0 { return st.deep }
        if lx == 1 || ly == 1 { return h & 3 == 0 ? st.base : st.light }
        if lx == 15 || ly == 15 { return st.dark }
        if h % 7 == 0 && abs(lx - ly + Int(h >> 8) % 5 - 2) < 1 { return st.dark }
        return h & 3 == 0 ? st.dark : st.base
    }
}
