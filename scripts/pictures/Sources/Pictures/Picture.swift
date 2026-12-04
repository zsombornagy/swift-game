@testable import EmberwickCore

/// Finished pixels, as the game makes them.
struct Picture {
    var width: Int, height: Int
    var pixels: [UInt32]

    init(_ pixels: [UInt32], width: Int, height: Int) { (self.pixels, self.width, self.height) = (pixels, width, height) }

    /// Every pixel becomes a square, so that browsers do not blur it.
    func enlarged(_ k: Int) -> Picture {
        var out = Picture([UInt32](repeating: 0, count: width * k * height * k), width: width * k, height: height * k)
        for y in 0..<out.height { for x in 0..<out.width { out.pixels[y * out.width + x] = pixels[y / k * width + x / k] } }
        return out
    }

    /// Side by side, in rows of so many. All have the size of the first.
    static func sheet(_ all: [Picture], columns: Int, gap: Int = 8) -> Picture {
        let w = all[0].width, h = all[0].height, rows = (all.count + columns - 1) / columns
        let width = columns * (w + gap) - gap, height = rows * (h + gap) - gap
        var out = Picture([UInt32](repeating: 0xFF1A_1423, count: width * height), width: width, height: height)
        for (k, p) in all.enumerated() {
            let left = k % columns * (w + gap), top = k / columns * (h + gap)
            for y in 0..<h { for x in 0..<w { out.pixels[(top + y) * width + left + x] = p.pixels[y * w + x] } }
        }
        return out
    }
}
