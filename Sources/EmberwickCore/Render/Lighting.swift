struct RGB: Sendable {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    static func mix(_ a: RGB, _ b: RGB, _ t: Float) -> RGB {
        RGB(lerp(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t))
    }
}

/// Turns the indexed canvas into RGB. Light is accumulated per pixel, then looked
/// up in a table with enough levels that gradients look smooth.
struct Lighting {
    static let bands = 64
    static let warm = RGB(1.0, 0.91, 0.73)

    let width: Int
    let height: Int
    private var light: [Float]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        light = [Float](repeating: 0, count: width * height)
    }

    mutating func begin() {
        light.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
    }

    mutating func add(x: Int, y: Int, radius: Float, strength: Float = 1) {
        let r = Int(radius)
        let y0 = max(0, y - r), y1 = min(height - 1, y + r)
        let x0 = max(0, x - r), x1 = min(width - 1, x + r)
        guard y0 <= y1, x0 <= x1, radius >= 1 else { return }
        let inv = 1 / (radius * radius)
        let w = width
        light.withUnsafeMutableBufferPointer { buf in
            for yy in y0...y1 {
                let dy = Float(yy - y)
                for xx in x0...x1 {
                    let dx = Float(xx - x)
                    let fall = 1 - (dx * dx + dy * dy) * inv
                    if fall > 0 { buf[yy * w + xx] += fall * strength }
                }
            }
        }
    }

    /// Lit ARGB for every (band, pixel value) pair, flag bits included.
    func table(ambient: RGB, tick: Int, hurt: Bool) -> [UInt32] {
        let base = Pal.cycled(tick: tick)
        var lut = [UInt32](repeating: 0, count: 256 * (Self.bands + 1))
        for b in 0...Self.bands {
            let lit = RGB.mix(ambient, Self.warm, Float(b) / Float(Self.bands))
            // Light may only ever brighten, so lamps disappear in daylight.
            var k = RGB(max(ambient.r, lit.r), max(ambient.g, lit.g), max(ambient.b, lit.b))
            if hurt { k = RGB(k.r * 1.15, k.g * 0.72, k.b * 0.72) }
            for value in 1..<256 {
                let c = value & Int(Pal.colorMask)
                let shaded = value & Int(Pal.shadeBit) != 0
                guard c < Pal.count else { continue }
                if c == 0 {
                    // A shadow on an upper layer darkens the layer beneath it.
                    if shaded { lut[b * 256 + value] = 0x6000_0000 }
                    continue
                }
                let dark: Float = shaded ? 0.62 : 1
                let r = UInt32(min(255, Float((base[c] >> 16) & 255) * k.r * dark))
                let g = UInt32(min(255, Float((base[c] >> 8) & 255) * k.g * dark))
                let bl = UInt32(min(255, Float(base[c] & 255) * k.b * dark))
                let alpha: UInt32 = value & Int(Pal.translucentBit) != 0 ? 0x7000_0000 : 0xFF00_0000
                lut[b * 256 + value] = alpha | r << 16 | g << 8 | bl
            }
        }
        return lut
    }

    /// Lights one layer. Index 0 becomes fully transparent.
    func resolve(_ canvas: Canvas, table: [UInt32], into out: inout [UInt32]) {
        let n = width * height
        out.withUnsafeMutableBufferPointer { out in
            canvas.pixels.withUnsafeBufferPointer { px in
                light.withUnsafeBufferPointer { light in
                    table.withUnsafeBufferPointer { table in
                        for i in 0..<n {
                            let c = Int(px[i])
                            if c == 0 { out[i] = 0; continue }
                            let band = Int(min(1, light[i]) * Float(Self.bands) + 0.5)
                            out[i] = table[band * 256 + c]
                        }
                    }
                }
            }
        }
    }
}
