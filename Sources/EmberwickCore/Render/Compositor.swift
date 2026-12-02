extension SIMD4 where Scalar == Float {
    /// The standard library's `clamped` is far too slow to run on every pixel.
    @inline(__always) func bounded(_ lo: Float, _ hi: Float) -> SIMD4<Float> {
        func fit(_ v: Float) -> Float { v < lo ? lo : v > hi ? hi : v }
        return SIMD4(fit(x), fit(y), fit(z), 0)
    }
}

/// Turns indexed canvases into finished pixels: color, then shadow, lamplight,
/// mist and smoke, all blended smoothly.
struct Compositor {
    private let palette = Pal.baseRGB.map { c in
        SIMD4<Float>(Float((c >> 16) & 255), Float((c >> 8) & 255), Float(c & 255), 0)
    }
    /// Shadows are bluish because the sky still lights them.
    private static let shadeTint = SIMD4<Float>(0.52, 0.46, 0.32, 0)

    var sky = Sky(clock: 0.5, ambient: RGB(1, 1, 1), gloom: 0)
    var water = Water()
    var tick = 0
    /// Multiplied into everything: the red flash of a hit, the dimming behind menus.
    var filter = SIMD4<Float>(repeating: 1)

    @inline(__always) private func pack(_ c: SIMD4<Float>, alpha: UInt32) -> UInt32 {
        let v = (c * filter).bounded(0, 255)
        return alpha << 24 | UInt32(v.x) << 16 | UInt32(v.y) << 8 | UInt32(v.z)
    }

    /// `depth` and `mirror` are only given for the layer that has water in it.
    func resolve(_ canvas: Canvas, lighting: Lighting, air: [SIMD4<Float>], depth: [UInt8] = [], mirror: Canvas? = nil,
                 into out: inout [UInt32]) {
        let w = canvas.width, h = canvas.height, last = lighting.height - 1
        let ambient = sky.ambient.simd, one = SIMD4<Float>(repeating: 1)
        let hazeColor = SIMD4<Float>(205, 214, 220, 0), noMirror: [UInt8] = []
        out.withUnsafeMutableBufferPointer { out in
        canvas.pixels.withUnsafeBufferPointer { px in
        canvas.feet.withUnsafeBufferPointer { feet in
        lighting.light.withUnsafeBufferPointer { light in
        lighting.shade.withUnsafeBufferPointer { shade in
        air.withUnsafeBufferPointer { air in
        depth.withUnsafeBufferPointer { depth in
        (mirror?.pixels ?? noMirror).withUnsafeBufferPointer { mirror in
        palette.withUnsafeBufferPointer { palette in
            for y in 0..<h {
                for x in 0..<w {
                    let i = y * w + x, value = px[i]
                    if value == 0 { out[i] = 0; continue }
                    let index = Int(value & Pal.colorMask), glows = value & Pal.glowBit != 0
                    let here = air[i]
                    var ground = i, high: Float = 0
                    if feet[i] != Canvas.flat {
                        // Upright things are lit like the ground just in front of them.
                        ground = clamp(Int(feet[i]) + 2, 0, last) * w + x
                        high = max(0, Float(Int(feet[i]) - y))
                    }
                    var lamp = light[ground]
                    let smoke = light[i].w
                    lamp.w = 0
                    // Very bright spots keep their hue instead of turning white.
                    let softened: Float = 1 + 0.42 * max(lamp.x, lamp.y)
                    let climb: Float = 1 + high * high * 0.00035
                    lamp *= 1 / (softened * climb)
                    let dark = shade[ground] * max(0, 1 - high * 0.045)
                    let open: SIMD4<Float> = one - Self.shadeTint * dark
                    var k: SIMD4<Float> = ambient * open * here.y
                    // Lamps fill in what daylight leaves dark, so they fade by day.
                    let room: SIMD4<Float> = (one - k * 0.92).bounded(0, 1)
                    k += lamp * room * (1 - dark * 0.25)

                    var c = palette[index]
                    if index == Int(Pal.water) && !depth.isEmpty && depth[i] > 0 {
                        var reflection: SIMD4<Float>?
                        var bright = false
                        if mirror[i] != 0 {
                            reflection = palette[Int(mirror[i] & Pal.colorMask)]
                            bright = mirror[i] & Pal.glowBit != 0
                        }
                        let s = water.color(x: lighting.originX + x, y: lighting.originY + y, depth: Int(depth[i]), air: here, reflection: reflection)
                        c = s.color
                        // Sparkles and mirrored flames shine in the dark too.
                        let shine: Float = bright ? 0.7 : s.sparkle * 0.45
                        k += (one - k).bounded(0, 1) * shine
                    }
                    if glows { k = k.bounded(1, 1.1) }
                    c *= k

                    // Mist lies low, so treetops and rooftops stand out of it.
                    let mist: Float = min(0.68, here.x * 0.78) * max(0.12, 1 - high * 0.022)
                    let haze: Float = min(0.8, mist + smoke) * (glows ? 0.35 : 1)
                    let lit: SIMD4<Float> = ambient * 0.92 + lamp * 0.75
                    c += (hazeColor * lit - c) * haze
                    out[i] = pack(c, alpha: value & Pal.translucentBit != 0 ? 0x70 : 255)
                }
            }
        }}}}}}}}}
    }

    /// Adds the player's shadow to the empty part of the player's layer, where
    /// the ground shows through.
    func resolvePlayerShadow(lighting: Lighting, ground: Canvas, into out: inout [UInt32]) {
        for i in out.indices where out[i] == 0 && lighting.playerShade[i] > 0 && ground.feet[i] == Canvas.flat {
            let lamp = min(1, lighting.light[i].x * 0.8)
            let a = lighting.playerShade[i] * (1 - lighting.shade[i]) * 0.42 * (1 - lamp * 0.6)
            out[i] = UInt32(clamp(a * 255, 0, 255)) << 24 | 0x0C0A22
        }
    }
}
