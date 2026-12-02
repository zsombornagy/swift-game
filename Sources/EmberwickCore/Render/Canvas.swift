struct Sprite: Sendable {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    init(width: Int, height: Int, pixels: [UInt8]? = nil) {
        self.width = width
        self.height = height
        self.pixels = pixels ?? [UInt8](repeating: 0, count: width * height)
    }

    /// Parses text art. With `mirrored`, the rows describe the left half only.
    init(_ art: String, mirrored: Bool = false) {
        let rows = art.split(separator: "\n").map { row -> [UInt8] in
            let half = row.map(Pal.index)
            return mirrored ? half + half.reversed() : half
        }
        let w = rows[0].count
        for (i, r) in rows.enumerated() {
            precondition(r.count == w, "sprite row \(i) is \(r.count) wide, expected \(w):\n\(art)")
        }
        self.init(width: w, height: rows.count, pixels: rows.flatMap { $0 })
    }

    subscript(x: Int, y: Int) -> UInt8 {
        get { x >= 0 && y >= 0 && x < width && y < height ? pixels[y * width + x] : 0 }
        set { if x >= 0 && y >= 0 && x < width && y < height { pixels[y * width + x] = newValue } }
    }

    mutating func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt8) {
        for yy in y..<max(y, y + h) { for xx in x..<max(x, x + w) { self[xx, yy] = c } }
    }

    /// Adds a one-pixel outline around everything opaque.
    func outlined(_ c: UInt8 = Pal.ink) -> Sprite {
        var out = self
        for y in 0..<height {
            for x in 0..<width where self[x, y] == 0 {
                if self[x - 1, y] != 0 || self[x + 1, y] != 0 || self[x, y - 1] != 0 || self[x, y + 1] != 0 {
                    out[x, y] = c
                }
            }
        }
        return out
    }
}

/// An indexed-color framebuffer and the handful of primitives the game needs.
struct Canvas {
    /// Marks a pixel that lies on the ground instead of standing up from it.
    static let flat = Int16.max

    let width: Int
    let height: Int
    var pixels: [UInt8]
    /// For every pixel, the row where the thing it belongs to touches the
    /// ground. Light, shadow and fog use it to tell near from far and low from high.
    var feet: [Int16]
    /// Applied to everything drawn until changed.
    var foot = Canvas.flat
    var glow: UInt8 = 0

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height)
        feet = [Int16](repeating: Canvas.flat, count: width * height)
    }

    mutating func clear(_ c: UInt8 = 0) {
        pixels.withUnsafeMutableBufferPointer { $0.update(repeating: c) }
        feet.withUnsafeMutableBufferPointer { $0.update(repeating: Canvas.flat) }
        foot = Canvas.flat
        glow = 0
    }

    /// Whatever is drawn next stands up from this row of the ground.
    mutating func stand(at row: Int) { foot = Int16(clamp(row, -2000, 2000)) }

    /// Everything drawn inside `body` gives off its own light.
    mutating func glowing(_ body: (inout Canvas) -> Void) {
        glow = Pal.glowBit
        body(&self)
        glow = 0
    }

    @inline(__always) mutating func set(_ x: Int, _ y: Int, _ c: UInt8) {
        if x >= 0 && y >= 0 && x < width && y < height {
            pixels[y * width + x] = c | glow
            feet[y * width + x] = foot
        }
    }

    mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt8) {
        let x0 = max(0, x), x1 = min(width, x + w)
        guard x0 < x1 else { return }
        for yy in max(0, y)..<max(0, max(y, min(height, y + h))) {
            for xx in x0..<x1 {
                pixels[yy * width + xx] = c | glow
                feet[yy * width + xx] = foot
            }
        }
    }

    /// `rise` below 1 shows the sprite climbing out of the ground. `bend` leans
    /// it sideways by that many pixels at the top while the base stays put.
    mutating func blit(_ s: Sprite, _ dx: Int, _ dy: Int, flip: Bool = false, remap: Remap? = nil,
                       translucent: Bool = false, rise: Float = 1, bend: Float = 0) {
        let rows = rise >= 1 ? s.height : max(0, Int(Float(s.height) * rise))
        let top = dy + s.height - rows
        let y0 = max(0, -top), y1 = min(rows, height - top)
        guard y0 < y1 else { return }
        let flag = (translucent ? Pal.translucentBit : 0) | glow
        for y in y0..<y1 {
            let up = 1 - Float(y) / Float(s.height)
            let left = dx + (bend == 0 ? 0 : Int((bend * up * up).rounded()))
            let x0 = max(0, -left), x1 = min(s.width, width - left)
            guard x0 < x1 else { continue }
            let src = y * s.width, dst = (y + top) * width + left
            for x in x0..<x1 {
                var c = s.pixels[src + (flip ? s.width - 1 - x : x)]
                if c == 0 { continue }
                if let remap { c = remap.map[Int(c)] }
                pixels[dst + x] = c | flag
                feet[dst + x] = foot
            }
        }
    }

    /// Draws a sprite upside down from `base`, as seen in water that ripples.
    mutating func mirror(_ s: Sprite, _ dx: Int, _ base: Int, flip: Bool, remap: Remap?, tick: Int, worldY: Int) {
        for r in 0..<s.height where base + r >= 0 && base + r < height {
            let sway = sin(Float(tick) * 0.07 + Float(worldY + r) * 0.55) * (0.6 + Float(r) * 0.04)
            let left = dx + Int(sway.rounded())
            let x0 = max(0, -left), x1 = min(s.width, width - left)
            guard x0 < x1 else { continue }
            let src = (s.height - 1 - r) * s.width, dst = (base + r) * width + left
            for x in x0..<x1 {
                let c = s.pixels[src + (flip ? s.width - 1 - x : x)]
                if c != 0 { pixels[dst + x] = (remap.map { $0.map[Int(c)] } ?? c) | glow }
            }
        }
    }

    mutating func disc(_ cx: Int, _ cy: Int, _ r: Int, _ c: UInt8) {
        for y in -r...r { for x in -r...r where x * x + y * y <= r * r + r / 2 { set(cx + x, cy + y, c) } }
    }

    mutating func line(_ a: Vec2, _ b: Vec2, _ c: UInt8) {
        let n = max(1, Int(max(abs(b.x - a.x), abs(b.y - a.y)).rounded(.up)))
        for i in 0...n {
            let t = Float(i) / Float(n)
            set(Int(lerp(a.x, b.x, t).rounded()), Int(lerp(a.y, b.y, t).rounded()), c)
        }
    }
}
