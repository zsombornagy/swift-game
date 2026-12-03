struct RGB: Sendable {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    static func mix(_ a: RGB, _ b: RGB, _ t: Float) -> RGB {
        RGB(lerp(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t))
    }
    static func * (a: RGB, s: Float) -> RGB { RGB(a.r * s, a.g * s, a.b * s) }
    /// Red, green, blue and a spare lane.
    var simd: SIMD4<Float> { SIMD4(r, g, b, 0) }
}

/// A lamp, flame or glow, in world pixels.
struct Light {
    static let lantern = RGB(1.0, 0.86, 0.62), fire = RGB(1.0, 0.68, 0.36), window = RGB(1.0, 0.76, 0.42)
    static let violet = RGB(0.72, 0.42, 1.0), moss = RGB(0.45, 1.0, 0.62), ice = RGB(0.45, 0.80, 1.0)

    /// What the king shines with, depending on whose power he uses.
    static func king(_ power: Biome?, after before: Biome?, age: Float) -> RGB {
        func color(_ b: Biome?) -> RGB { b == .autumn ? fire : b == .fen ? moss : b == .snow ? ice : violet }
        let t = smoothstep(0, 40, age), a = color(before), b = color(power)
        return RGB(lerp(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t))
    }

    var pos: Vec2
    var radius: Float
    var color: RGB
    var strength: Float = 1
    /// Tiny lights are not worth casting shadows from.
    var casts = true
}

/// Something upright that stops lamplight: a circle on the ground, in world pixels.
struct Occluder {
    var pos: Vec2
    var radius: Float
}

/// Light, shadow and smoke around the view, gathered each frame and then read
/// per pixel by `Compositor`.
///
/// Everything is computed at fixed places in the world, never on the screen, so
/// scrolling cannot make it shimmer. The buffers reach past the bottom of the
/// view because a tall thing is lit by the ground it stands on.
struct Lighting {
    static let below = 64

    let width: Int
    let height: Int
    private(set) var originX = 0, originY = 0

    /// Lamplight in red, green and blue, and smoke in the last lane.
    private(set) var light: [SIMD4<Float>]
    /// How much daylight or moonlight is blocked, 0 to 1.
    private(set) var shade: [Float]
    /// The player's own shadow, which must glide along with the player.
    private(set) var playerShade: [Float]

    // Lamps are summed on a grid of every second world pixel and smoothed up.
    private let columns: Int, rows: Int
    private var grid: [SIMD4<Float>]
    private static let bins = 1024
    private var reach = [Float](repeating: 0, count: Lighting.bins)
    private var strip: [Float] = []

    init(width: Int, height: Int) {
        self.width = width
        self.height = height + Self.below
        columns = width / 2 + 2
        rows = (height + Self.below) / 2 + 2
        let n = width * self.height
        light = [SIMD4<Float>](repeating: .zero, count: n)
        shade = [Float](repeating: 0, count: n)
        playerShade = shade
        grid = [SIMD4<Float>](repeating: .zero, count: columns * rows)
    }

    mutating func begin(originX: Int, originY: Int) {
        self.originX = originX
        self.originY = originY
        shade.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        playerShade.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        grid.withUnsafeMutableBufferPointer { $0.update(repeating: .zero) }
    }

    // MARK: - Lamps

    /// Grows steadily with angle, 0 to 4 for a full turn, without trigonometry.
    @inline(__always) private static func turn(_ x: Float, _ y: Float) -> Float {
        let a = x / (abs(x) + abs(y) + 1e-6)
        return y >= 0 ? 1 - a : 3 + a
    }

    /// For every direction around the light, how far it gets before hitting something.
    private mutating func castRays(_ l: Light, _ occluders: [Occluder]) -> Bool {
        let n = Self.bins
        var any = false
        reach.withUnsafeMutableBufferPointer { reach in
            reach.update(repeating: .infinity)
            for o in occluders {
                let to = o.pos - l.pos, d = to.length
                // A lamp does not shadow itself, nor the thing it hangs on.
                guard d > o.radius + 3, d < l.radius + o.radius else { continue }
                any = true
                let s = o.radius / d, c = (1 - s * s).squareRoot()
                let u = to * (1 / d), v = u.perpendicular
                let a = u * c - v * s, b = u * c + v * s
                let from = Self.turn(a.x, a.y) * Float(n / 4)
                var until = Self.turn(b.x, b.y) * Float(n / 4)
                if until < from { until += Float(n) }
                for k in Int(from)...Int(until) { reach[k & (n - 1)] = min(reach[k & (n - 1)], d) }
            }
        }
        return any
    }

    mutating func add(_ l: Light, occluders: [Occluder] = []) {
        let baseX = originX & ~1, baseY = originY & ~1
        let cx = l.pos.x - Float(baseX), cy = l.pos.y - Float(baseY), r = l.radius
        let x0 = max(0, Int((cx - r) / 2)), x1 = min(columns - 1, Int((cx + r) / 2) + 1)
        let y0 = max(0, Int((cy - r) / 2)), y1 = min(rows - 1, Int((cy + r) / 2) + 1)
        guard x0 <= x1, y0 <= y1, r >= 1, cx + r > 0, cy + r > 0 else { return }
        let shadowed = l.casts && castRays(l, occluders)
        let color = l.color.simd * l.strength, inv = 1 / (r * r), w = columns, n = Self.bins
        grid.withUnsafeMutableBufferPointer { grid in
            reach.withUnsafeBufferPointer { reach in
                for y in y0...y1 {
                    let dy = Float(y * 2) - cy
                    for x in x0...x1 {
                        let dx = Float(x * 2) - cx
                        let d2 = dx * dx + dy * dy
                        let fall = 1 - d2 * inv
                        guard fall > 0 else { continue }
                        var open: Float = 1
                        if shadowed {
                            // Four rays a little apart give the shadow a soft edge
                            // that widens with distance, as a real flame does.
                            let d = d2.squareRoot(), k = Int(Self.turn(dx, dy) * Float(n / 4))
                            var blocked: Float = 0
                            blocked += clamp((d - reach[(k - 8) & (n - 1)]) * 0.2, 0, 1)
                            blocked += clamp((d - reach[(k - 3) & (n - 1)]) * 0.2, 0, 1)
                            blocked += clamp((d - reach[(k + 3) & (n - 1)]) * 0.2, 0, 1)
                            blocked += clamp((d - reach[(k + 8) & (n - 1)]) * 0.2, 0, 1)
                            open = 1 - blocked * 0.215
                        }
                        grid[y * w + x] += color * (fall * fall * open)
                    }
                }
            }
        }
    }

    /// A soft puff that fog and lamplight treat as thicker air.
    mutating func addSmoke(_ p: Vec2, radius r: Float, density: Float) {
        let cx = p.x - Float(originX & ~1), cy = p.y - Float(originY & ~1)
        let x0 = max(0, Int((cx - r) / 2)), x1 = min(columns - 1, Int((cx + r) / 2) + 1)
        let y0 = max(0, Int((cy - r) / 2)), y1 = min(rows - 1, Int((cy + r) / 2) + 1)
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 {
            for x in x0...x1 {
                let dx = Float(x * 2) - cx, dy = Float(y * 2) - cy
                let fall = 1 - (dx * dx + dy * dy) / (r * r)
                if fall > 0 { grid[y * columns + x].w += fall * fall * density }
            }
        }
    }

    /// Runs `amount` for every point of the lamp grid within `r` of `p`, and adds
    /// that much light and glowing haze. `amount` gets the offset and the distance.
    private mutating func pour(_ p: Vec2, _ r: Float, _ color: RGB, _ strength: Float, _ haze: Float, _ amount: (Float, Float, Float) -> Float) {
        let cx = p.x - Float(originX & ~1), cy = p.y - Float(originY & ~1)
        let x0 = max(0, Int((cx - r) / 2)), x1 = min(columns - 1, Int((cx + r) / 2) + 1)
        let y0 = max(0, Int((cy - r) / 2)), y1 = min(rows - 1, Int((cy + r) / 2) + 1)
        guard x0 <= x1, y0 <= y1, strength > 0 else { return }
        var add = color.simd * strength
        add.w = haze
        for y in y0...y1 {
            for x in x0...x1 {
                let dx = Float(x * 2) - cx, dy = Float(y * 2) - cy
                let d = (dx * dx + dy * dy).squareRoot()
                guard d < r else { continue }
                let a = amount(dx, dy, d)
                if a > 0 { grid[y * columns + x] += add * a }
            }
        }
    }

    /// Shafts of light in all directions, turning slowly as `turn` grows.
    mutating func addBeams(_ p: Vec2, radius r: Float, turn: Float, color: RGB, strength: Float, haze: Float) {
        pour(p, r, color, strength, haze) { dx, dy, d in
            let a = atan2(dy, dx), fall = 1 - d * d / (r * r)
            let wave: Float = sin(a * 7 + turn) * 0.6 + sin(a * 4 - turn * 1.3) * 0.5
            // They grow out of one glow in the middle.
            let core = max(0, 1 - d / 36)
            return fall * max(core, smoothstep(0.05, 0.85, wave))
        }
    }

    /// A circle of light on the ground, `width` to each side of `radius`.
    mutating func addRing(_ p: Vec2, radius: Float, width: Float, color: RGB, strength: Float, haze: Float) {
        pour(p, radius + width, color, strength, haze) { _, _, d in
            let u = (d - radius) / width, f = 1 - u * u
            return f > 0 ? f * f : 0
        }
    }

    /// Doubles the lamp grid to full size. Call once everything has been added.
    mutating func finish() {
        let ox = originX & 1, oy = originY & 1, w = width, h = height, c = columns
        light.withUnsafeMutableBufferPointer { out in
            grid.withUnsafeBufferPointer { grid in
                for y in 0..<h {
                    let a = ((y + oy) >> 1) * c, b = (y + oy) & 1 == 0 ? a : a + c
                    for x in 0..<w {
                        let i = (x + ox) >> 1, j = i + ((x + ox) & 1)
                        out[y * w + x] = ((grid[a + i] + grid[b + j]) + (grid[a + j] + grid[b + i])) * 0.25
                    }
                }
            }
        }
    }

    // MARK: - Shadows from the sky

    /// Lays a sprite's outline on the ground, away from the sun. `left` and
    /// `base` are in layer pixels; overlapping shadows do not add up.
    mutating func cast(_ s: Sprite, left: Float, base: Float, flip: Bool = false, sky: Sky, byPlayer: Bool = false) {
        let lean = sky.shadow.x, up = -sky.shadow.y
        guard sky.shadowStrength > 0.01 else { return }
        let reach = lean * Float(s.height)
        let x0 = max(0, Int((left + min(0, reach)).rounded(.down)) - 1)
        let x1 = min(width, Int((left + Float(s.width) + max(0, reach)).rounded(.up)) + 2)
        let bottom = Int(base.rounded(.down)), length = Int(Float(s.height) * up) + 1
        guard x0 < x1, bottom >= 0, bottom - length < height else { return }
        if strip.count < width + 2 { strip = [Float](repeating: 0, count: width + 2) }
        // Shadows are long and flat, so each row of ground is hit by several
        // rows of the sprite. Sampling a few keeps the edges smooth.
        let samples = 4, share = sky.shadowStrength / Float(samples)
        let w = width, h = height
        func lay(_ out: UnsafeMutableBufferPointer<Float>, _ strip: UnsafeMutableBufferPointer<Float>, _ px: UnsafeBufferPointer<UInt8>) {
            for r in 0..<length {
                let y = bottom - r
                guard y >= 0, y < h else { continue }
                for x in x0..<x1 { strip[x] = 0 }
                for k in 0..<samples {
                    let high = (Float(r) + (Float(k) + 0.5) / Float(samples)) / up
                    let row = s.height - 1 - Int(high)
                    guard row >= 0 else { break }
                    let start = left + lean * high, whole = start.rounded(.down)
                    let part = (start - whole) * share, rest = share - part
                    for x in 0..<s.width where px[row * s.width + (flip ? s.width - 1 - x : x)] != 0 {
                        let at = Int(whole) + x
                        if at >= x0 && at < x1 { strip[at] += rest }
                        if at + 1 >= x0 && at + 1 < x1 { strip[at + 1] += part }
                    }
                }
                for x in x0..<x1 where strip[x] > out[y * w + x] { out[y * w + x] = strip[x] }
            }
        }
        s.pixels.withUnsafeBufferPointer { px in
            strip.withUnsafeMutableBufferPointer { strip in
                if byPlayer { playerShade.withUnsafeMutableBufferPointer { lay($0, strip, px) } }
                else { shade.withUnsafeMutableBufferPointer { lay($0, strip, px) } }
            }
        }
    }

    /// A plain shadow, `left` to `right` of every row. Both may lie between two pixels.
    mutating func darken(_ left: Float, _ right: Float, rows: Range<Int>, _ dark: Float) {
        let x0 = max(0, Int(left.rounded(.down))), x1 = min(width, Int(right.rounded(.up)))
        guard x0 < x1 else { return }
        for y in rows where y >= 0 && y < height {
            for x in x0..<x1 {
                let covered = min(1, Float(x + 1) - left, right - Float(x))
                shade[y * width + x] = max(shade[y * width + x], dark * covered)
            }
        }
    }

    /// Takes the shadow off a ring on the ground, except where `gap` says so.
    mutating func clearRing(_ cx: Int, _ cy: Int, _ inner: Float, _ outer: Float, gap: (Vec2) -> Bool) {
        let reach = Int(outer) + 1
        for y in max(0, cy - reach)..<max(0, max(cy - reach, min(height, cy + reach))) {
            for x in max(0, cx - reach)..<max(0, max(cx - reach, min(width, cx + reach))) {
                let d = Vec2(Float(x - cx) + 0.5, Float(y - cy) + 0.5), r = d.length
                if r >= inner, r < outer, !gap(d) { shade[y * width + x] = 0 }
            }
        }
    }

    /// The dark spot right under something, there at any time of day.
    mutating func contact(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, byPlayer: Bool = false) {
        for y in max(0, cy - ry)..<max(0, max(cy - ry, min(height, cy + ry + 1))) {
            for x in max(0, cx - rx)..<max(0, max(cx - rx, min(width, cx + rx + 1))) {
                let u = Float(x - cx) / (Float(rx) + 0.5), v = Float(y - cy) / (Float(ry) + 0.5)
                let dark = min(0.75, (1 - u * u - v * v) * 1.5)
                guard dark > 0 else { continue }
                if byPlayer { playerShade[y * width + x] = max(playerShade[y * width + x], dark) }
                else { shade[y * width + x] = max(shade[y * width + x], dark) }
            }
        }
    }
}
