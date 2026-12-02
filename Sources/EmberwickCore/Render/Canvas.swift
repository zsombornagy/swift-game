import Foundation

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

/// 4x4 ordered dither matrix, values 0..<16. Used for light, fades and shading.
let bayer4: [UInt8] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

@inline(__always) func bayer(_ x: Int, _ y: Int) -> Float {
    (Float(bayer4[(y & 3) * 4 + (x & 3)]) + 0.5) / 16
}

/// An indexed-color framebuffer and the handful of primitives the game needs.
struct Canvas {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height)
    }

    mutating func clear(_ c: UInt8 = 0) {
        pixels.withUnsafeMutableBufferPointer { $0.update(repeating: c) }
    }

    @inline(__always) mutating func set(_ x: Int, _ y: Int, _ c: UInt8) {
        if x >= 0 && y >= 0 && x < width && y < height { pixels[y * width + x] = c }
    }

    mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt8) {
        let x0 = max(0, x), x1 = min(width, x + w)
        guard x0 < x1 else { return }
        for yy in max(0, y)..<max(0, max(y, min(height, y + h))) {
            for xx in x0..<x1 { pixels[yy * width + xx] = c }
        }
    }

    /// `opacity` is resolved by ordered dithering: indexed color has no alpha.
    /// The pattern is anchored to the sprite, so it does not crawl when scrolling.
    mutating func blit(_ s: Sprite, _ dx: Int, _ dy: Int, flip: Bool = false,
                       remap: Remap? = nil, opacity: Float = 1) {
        let x0 = max(0, -dx), x1 = min(s.width, width - dx)
        let y0 = max(0, -dy), y1 = min(s.height, height - dy)
        guard x0 < x1, y0 < y1, opacity > 0 else { return }
        for y in y0..<y1 {
            let src = y * s.width, dst = (y + dy) * width + dx
            for x in x0..<x1 {
                var c = s.pixels[src + (flip ? s.width - 1 - x : x)]
                if c == 0 { continue }
                if opacity < 1 && bayer(x, y) >= opacity { continue }
                if let remap { c = remap.map[Int(c)] }
                pixels[dst + x] = c
            }
        }
    }

    /// Soft contact shadow: dithered ellipse, so ground detail shows through.
    /// The checkerboard belongs to the shadow, not the screen.
    mutating func shadow(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int) {
        for y in -ry...ry {
            for x in -rx...rx {
                let d = Float(x * x) / Float(rx * rx) + Float(y * y) / Float(max(1, ry * ry))
                if d <= 1 && (d < 0.55 || (x + y) & 1 == 0) { set(cx + x, cy + y, Pal.shadow) }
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
