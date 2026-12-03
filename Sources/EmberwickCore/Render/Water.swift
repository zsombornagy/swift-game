/// Colors one pixel of open water: depth, drifting ripples, waves that roll in
/// and break on the shore, reflections and glints.
struct Water {
    private static let size = 128
    /// Two smooth noise fields that tile, so they can scroll forever.
    private let ripple: [Float]
    /// Shallow to deep, for clear, murky and icy water.
    private let clear: [SIMD4<Float>], murky: [SIMD4<Float>], icy: [SIMD4<Float>]
    /// What they are made of, from the shore outward, by the names themes have for them.
    static let colors: [(name: String, color: RGB)] = [
        ("clear1", RGB(0.36, 0.71, 0.74)), ("clear2", RGB(0.22, 0.50, 0.72)), ("clear3", RGB(0.15, 0.34, 0.60)),
        ("murky1", RGB(0.42, 0.52, 0.34)), ("murky2", RGB(0.24, 0.39, 0.34)), ("murky3", RGB(0.14, 0.26, 0.28)),
        ("icy1", RGB(0.68, 0.87, 0.92)), ("icy2", RGB(0.38, 0.63, 0.80)), ("icy3", RGB(0.22, 0.43, 0.66)),
    ]
    /// The same, as a theme has them. Both looks take their water from here.
    static func stops(_ theme: Theme) -> (clear: [RGB], murky: [RGB], icy: [RGB]) {
        let c = colors.map { theme.water[$0.name] ?? $0.color }
        return (Array(c[0..<3]), Array(c[3..<6]), Array(c[6..<9]))
    }
    private static let steps = 7
    static let maxDepth = 24

    private var slideA: Float = 0, slideB: Float = 0, time: Float = 0
    private var glint = SIMD4<Float>.zero

    init() {
        let noise = Noise(seed: 5150), n = Self.size
        var r = [Float](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n {
                var sum: Float = 0
                for (cells, weight) in [(8, Float(0.65)), (16, 0.35)] {
                    // Wrapping the lattice makes the far edge meet the near one.
                    let fx = Float(x * cells) / Float(n), fy = Float(y * cells * 2) / Float(n)
                    let ix = Int(fx), iy = Int(fy)
                    let tx = smoothstep(0, 1, fx - Float(ix)), ty = smoothstep(0, 1, fy - Float(iy))
                    func at(_ i: Int, _ j: Int) -> Float { noise.cell(i % cells + cells * 100, j % (cells * 2)) }
                    sum += lerp(lerp(at(ix, iy), at(ix + 1, iy), tx), lerp(at(ix, iy + 1), at(ix + 1, iy + 1), tx), ty) * weight
                }
                r[y * n + x] = sum
            }
        }
        ripple = r
        func ramp(_ stops: [RGB]) -> [SIMD4<Float>] {
            (0..<Self.steps).map { k in
                let t = Float(k) / Float(Self.steps - 1) * Float(stops.count - 1), i = min(Int(t), stops.count - 2)
                return RGB.mix(stops[i], stops[i + 1], t - Float(i)).simd * 255
            }
        }
        let stops = Self.stops(Theme.current)
        clear = ramp(stops.clear)
        murky = ramp(stops.murky)
        icy = ramp(stops.icy)
    }

    mutating func begin(tick: Int, sky: Sky) {
        time = Float(tick)
        slideA = time * 0.055
        slideB = time * 0.038
        glint = sky.glint.simd * 255
    }

    /// `x` and `y` are world pixels, `depth` is the distance to land, `air` comes
    /// from `Atmosphere`. Returns the unlit color and how much of it sparkles.
    @inline(__always)
    func color(x: Int, y: Int, depth: Int, air: SIMD4<Float>, reflection: SIMD4<Float>?) -> (color: SIMD4<Float>, sparkle: Float) {
        let n = Self.size, mask = n - 1
        let ax = Float(x) + slideA, ia = Int(ax.rounded(.down)), fa = ax - Float(ia)
        let bx = Float(x) * 1.0 - slideB, ib = Int(bx.rounded(.down)), fb = bx - Float(ib)
        let ra = (y & mask) * n, rb = ((y + 57) & mask) * n
        let a = ripple[ra + (ia & mask)] * (1 - fa) + ripple[ra + ((ia + 1) & mask)] * fa
        let b = ripple[rb + ((ib + 31) & mask)] * (1 - fb) + ripple[rb + ((ib + 32) & mask)] * fb

        let d = Float(depth)
        let wobble = (a - 0.5) * 7
        let step = clamp(Int((d + wobble) / Float(Self.maxDepth) * Float(Self.steps)), 0, Self.steps - 1)
        var c = clear[step]
        if air.z > 0.01 { c += (murky[step] - c) * min(1, air.z * 1.15) }
        if air.w > 0.01 { c += (icy[step] - c) * min(1, air.w * 1.15) }

        if let reflection { c += (reflection * 0.72 - c) * 0.5 }

        // Where the two fields cancel, thin bright lines wander about.
        let line = abs(a - b)
        let shallow = 1 - min(1, d / Float(Self.maxDepth))
        var sparkle: Float = 0
        if line < 0.010 + shallow * 0.024 {
            c += (SIMD4(235, 250, 250, 0) - c) * (0.06 + shallow * 0.26)
        }
        // Crests out in the open catch the sun or moon in short flat dashes.
        let crestHeight = a + b - Float((y &* 7) & 3) * 0.05
        if crestHeight > 1.10 && line < 0.016 + (crestHeight - 1.10) * 0.07 {
            sparkle = 0.8
            c += (glint - c) * 0.55
        }

        // Waves roll toward the shore, then fizzle into a ragged line of foam.
        if depth <= 11 {
            let phase = d * 0.135 + time * 0.0065 + a * 0.55
            let crest = phase - phase.rounded(.down)
            let edge = d < 1.7 + (b - 0.5) * 2.4 + sin(time * 0.04 + a * 12) * 0.6
            if edge { c += (SIMD4(240, 250, 248, 0) - c) * 0.72 }
            else if crest < 0.12 && b > 0.40 { c += (SIMD4(225, 244, 246, 0) - c) * 0.42 * (1 - d / 13) }
        }
        return (c, sparkle)
    }
}
