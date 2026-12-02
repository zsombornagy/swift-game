import Foundation

struct RGB: Sendable {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    static func mix(_ a: RGB, _ b: RGB, _ t: Float) -> RGB {
        RGB(lerp(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t))
    }
}

/// Turns the indexed canvas into RGB. Light is accumulated per pixel, then
/// quantized to a few bands with ordered dithering so it stays pixel art.
struct Lighting {
    static let bands = 16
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

    /// `ui` is composited on top, unlit. The camera position anchors the dither
    /// pattern to the world; anchored to the screen it would flicker on scroll.
    func resolve(_ canvas: Canvas, ui: Canvas, ambient: RGB, tick: Int, camX: Int, camY: Int, into out: inout [UInt32]) {
        let base = Pal.cycled(tick: tick)
        let colors = Pal.count
        var lut = [UInt32](repeating: 0, count: colors * (Self.bands + 1))
        for b in 0...Self.bands {
            let t = Float(b) / Float(Self.bands)
            let lit = RGB.mix(ambient, Self.warm, t)
            // Light may only ever brighten, so lamps disappear in daylight.
            let k = RGB(max(ambient.r, lit.r), max(ambient.g, lit.g), max(ambient.b, lit.b))
            for c in 0..<colors {
                let rgb = base[c]
                let r = UInt32(min(255, Float((rgb >> 16) & 255) * k.r))
                let g = UInt32(min(255, Float((rgb >> 8) & 255) * k.g))
                let bl = UInt32(min(255, Float(rgb & 255) * k.b))
                lut[b * colors + c] = 0xFF00_0000 | r << 16 | g << 8 | bl
            }
        }
        let w = width, h = height
        out.withUnsafeMutableBufferPointer { out in
            canvas.pixels.withUnsafeBufferPointer { px in
                ui.pixels.withUnsafeBufferPointer { ui in
                    light.withUnsafeBufferPointer { light in
                        lut.withUnsafeBufferPointer { lut in
                            for y in 0..<h {
                                for x in 0..<w {
                                    let i = y * w + x
                                    if ui[i] != 0 {
                                        out[i] = 0xFF00_0000 | base[Int(ui[i])]
                                        continue
                                    }
                                    let level = min(1, light[i]) * Float(Self.bands)
                                    let band = min(Self.bands, Int(level + bayer(x + camX, y + camY)))
                                    out[i] = lut[band * colors + Int(px[i])]
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
