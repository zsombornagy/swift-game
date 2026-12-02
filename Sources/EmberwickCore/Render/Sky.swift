/// Where the light comes from at this time of day, and what the air is like.
struct Sky: Sendable {
    var ambient: RGB
    /// How far the shadow of something one pixel tall reaches. It always points
    /// up the screen a little, and swings from west to east during the day.
    var shadow: Vec2
    /// How dark those shadows are.
    var shadowStrength: Float
    var clouds: Float
    var mist: Float
    /// Sparkle on the water.
    var glint: RGB

    /// `clock` is 0 at midnight and 0.5 at noon. `gloom` is how much of the sky
    /// is hidden, 0 to 1.
    init(clock: Float, ambient: RGB, gloom: Float) {
        self.ambient = ambient
        let day = (clock - 0.24) / 0.52
        var night = (clock - 0.78) / 0.44
        if night < -0.5 { night += 1 / 0.44 }
        let open = 1 - gloom * 0.8
        // The sun rises in the east (right) and sets in the west; the moon follows it.
        func swing(_ u: Float) -> Float {
            let lean = -cos(u * .pi) / max(0.05, sin(u * .pi)) * 0.8
            return lean / (1 + (lean / 2.3) * (lean / 2.3)).squareRoot()
        }
        if day > 0 && day < 1 {
            shadow = Vec2(swing(day), -0.40)
            shadowStrength = smoothstep(0, 0.10, day) * smoothstep(0, 0.10, 1 - day) * 0.95 * open
        } else if night > 0 && night < 1 {
            shadow = Vec2(swing(night), -0.40)
            shadowStrength = smoothstep(0, 0.15, night) * smoothstep(0, 0.15, 1 - night) * 0.55 * open
        } else {
            shadow = Vec2(0, -0.40)
            shadowStrength = 0
        }
        let sunlit = smoothstep(0.26, 0.36, clock) * smoothstep(0.26, 0.36, 1 - clock)
        clouds = sunlit * 0.30 * open
        // Mist gathers overnight, is thickest at dawn and burns off by mid-morning.
        let dawn = smoothstep(0.10, 0.25, clock) * (1 - smoothstep(0.30, 0.42, clock))
        mist = 0.28 + 0.72 * dawn + 0.34 * (1 - sunlit) * (1 - dawn)
        let low = max(0, 1 - abs(clock - 0.5) / 0.26)
        glint = RGB.mix(RGB(0.75, 0.82, 1.0), RGB.mix(RGB(1.0, 0.78, 0.48), RGB(1, 1, 0.95), min(1, low * 2)), smoothstep(0.20, 0.28, clock) * smoothstep(0.20, 0.28, 1 - clock))
    }
}

/// Slow changes across the island: where mist settles, how murky or icy the
/// water is, and drifting clouds. Sampled every eight world pixels and blended.
struct Atmosphere {
    static let cell = 8

    let width: Int
    let height: Int
    /// Mist, sunlight, murk and ice for every pixel of the layer.
    private(set) var air: [SIMD4<Float>]
    private let noise = Noise(seed: 90210)
    /// Mist, unused, murk and ice for every tile, blurred over its neighbours.
    private var land = Grid<SIMD4<Float>>(size: 0, repeating: .zero)
    private var samples: [SIMD4<Float>]
    private let columns: Int, rows: Int

    /// `old` already knows the lay of the land.
    init(width: Int, height: Int, like old: Atmosphere? = nil) {
        if let old { land = old.land }
        self.width = width
        self.height = height
        columns = width / Self.cell + 3
        rows = height / Self.cell + 3
        air = [SIMD4<Float>](repeating: .zero, count: width * height)
        samples = [SIMD4<Float>](repeating: .zero, count: columns * rows)
    }

    /// The same for the whole map, so it is worked out once and kept.
    private mutating func survey(_ world: World) {
        land = Grid(size: world.size, repeating: .zero)
        land.forEachTile { t in
            let b = world.biome[t]
            let mist: Float = world.ground[t] == .water ? 0.95 : [0.42, 0.38, 1.15, 0.62][b.rawValue]
            // The sea is much the same on every coast; ponds take after their land.
            let inland: Float = world.sea[t] ? 0.1 : 1
            land[t] = SIMD4(mist, 0, b == .fen ? inland : 0, b == .snow ? inland : 0)
        }
        let r = 4, n = world.size, share = 1 / Float(2 * r + 1)
        for (dx, dy) in [(1, 0), (0, 1)] {
            let from = land
            for line in 0..<n {
                /// The tile `k` along this row or column, or the last one before the edge.
                func at(_ k: Int) -> Tile { Tile(dx * clamp(k, 0, n - 1) + dy * line, dy * clamp(k, 0, n - 1) + dx * line) }
                var sum = SIMD4<Float>.zero
                for k in -r...r { sum += from[at(k)] }
                for k in 0..<n {
                    land[at(k)] = sum * share
                    sum += from[at(k + r + 1)] - from[at(k - r)]
                }
            }
        }
    }

    private func land(atX x: Float, y: Float) -> SIMD4<Float> {
        let limit = Float(land.size) - 1.001
        let fx = clamp(x / Float(tileSize) - 0.5, 0, limit), fy = clamp(y / Float(tileSize) - 0.5, 0, limit)
        let ix = Int(fx), iy = Int(fy), tx = fx - Float(ix), ty = fy - Float(iy)
        let top = land[Tile(ix, iy)] * (1 - tx) + land[Tile(ix + 1, iy)] * tx
        let bottom = land[Tile(ix, iy + 1)] * (1 - tx) + land[Tile(ix + 1, iy + 1)] * tx
        return top * (1 - ty) + bottom * ty
    }

    mutating func update(_ world: World, sky: Sky, tick: Int, originX: Int, originY: Int) {
        if land.size != world.size { survey(world) }
        let s = Self.cell, t = Float(tick)
        let gx = Int((Float(originX) / Float(s)).rounded(.down)), gy = Int((Float(originY) / Float(s)).rounded(.down))
        for j in 0..<rows {
            for i in 0..<columns {
                let x = Float((gx + i) * s), y = Float((gy + j) * s)
                var v = land(atX: x, y: y)
                // Two sheets drift past each other, so wisps form and dissolve.
                let a = noise.value(x * 0.014 - t * 0.0035, y * 0.026)
                let b = noise.value(x * 0.031 + t * 0.0028 + 40, y * 0.052 + t * 0.0012)
                v.x *= sky.mist * smoothstep(0.20, 0.85, a * 0.62 + b * 0.38) * 1.15
                let cloud = smoothstep(0.50, 0.68, noise.fbm(x * 0.0052 - t * 0.0011, y * 0.0075 + t * 0.0004, octaves: 2))
                // Ground is never evenly colored; this varies it by a few percent.
                let tone = (noise.value(x * 0.011 + 300, y * 0.015) - 0.5) * 0.16
                v.y = 1 + tone - cloud * sky.clouds
                samples[j * columns + i] = v
            }
        }
        let ox = originX - gx * s, oy = originY - gy * s, w = width, c = columns
        air.withUnsafeMutableBufferPointer { out in
            samples.withUnsafeBufferPointer { samples in
                for y in 0..<height {
                    let row = (y + oy) / s, ty = Float((y + oy) % s) / Float(s)
                    for x in 0..<w {
                        let i = row * c + (x + ox) / s, tx = Float((x + ox) % s) / Float(s)
                        let top = samples[i] + (samples[i + 1] - samples[i]) * tx
                        let bottom = samples[i + c] + (samples[i + c + 1] - samples[i + c]) * tx
                        out[y * w + x] = top + (bottom - top) * ty
                    }
                }
            }
        }
    }
}
