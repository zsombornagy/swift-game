/// Finished ARGB images, back to front. The first three are
/// `layerWidth` x `layerHeight`; the interface is `width` x `height`.
public struct Layers: Sendable {
    public let width: Int, height: Int
    public var layerWidth: Int { width + 2 * Game.margin }
    public var layerHeight: Int { height + 2 * Game.margin }

    public internal(set) var back: [UInt32]
    public internal(set) var player: [UInt32]
    public internal(set) var front: [UInt32]
    public internal(set) var ui: [UInt32]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        back = [UInt32](repeating: 0, count: (width + 2 * Game.margin) * (height + 2 * Game.margin))
        player = back
        front = back
        ui = [UInt32](repeating: 0, count: width * height)
    }
}

extension Game {
    /// The largest view. Beyond it, odd window shapes do get a border.
    public static let maxWidth = 640, maxHeight = 360

    var viewWidth: Int { layers.width }
    var viewHeight: Int { layers.height }

    /// Fills a window of so many screen pixels. Every game pixel covers the same
    /// whole number of screen pixels, or the art would smear, and what is left
    /// over shows more of the world. Returns that number. Call `render` after it
    /// if the size of `layers` changed.
    public func fit(width: Int, height: Int) -> Int {
        let scale = max(1, min(width / Game.width, height / Game.height))
        // Rounded up, so that no sliver stays empty.
        let w = clamp((width + scale - 1) / scale, Game.width, Game.maxWidth)
        let h = clamp((height + scale - 1) / scale, Game.height, Game.maxHeight)
        if w != viewWidth || h != viewHeight {
            layers = Layers(width: w, height: h)
            makeCanvases()
        }
        return scale
    }

    func makeCanvases() {
        let w = layers.layerWidth, h = layers.layerHeight
        canvas = Canvas(width: w, height: h)
        playerCanvas = canvas
        frontCanvas = canvas
        mirrorCanvas = canvas
        ui = Canvas(width: viewWidth, height: viewHeight)
        lighting = Lighting(width: w, height: h)
        atmosphere = Atmosphere(width: w, height: h, like: atmosphere)
    }

    /// Where to place the layers, in fractional game pixels from the top left
    /// of the view. `blend` runs from the previous step (0) to the latest (1),
    /// which keeps scrolling smooth at any refresh rate. The player has an
    /// offset of their own, so they glide instead of wobbling against the camera.
    public func layerOffsets(blend: Float) -> (world: Vec2, player: Vec2) {
        let view = previousCamera + (camera - previousCamera) * blend - Vec2(Float(viewWidth / 2), Float(viewHeight / 2))
        // The layers only overhang the view by so much.
        let slack = Float(Game.margin)
        let world = Vec2(clamp(Float(layerOrigin.x) - view.x, -2 * slack, 0), clamp(Float(layerOrigin.y) - view.y, -2 * slack, 0))
        let p = previousPlayerPos + (player.pos - previousPlayerPos) * blend
        return (world, world + p - Vec2(Float(playerPixel.x), Float(playerPixel.y)))
    }

    /// The same in whole screen pixels, for windows where a game pixel covers `scale` of them.
    public func placement(blend: Float, scale: Int) -> (world: Vec2, player: Vec2) {
        let o = layerOffsets(blend: blend), s = Float(scale)
        func place(_ world: Float, _ player: Float, still: Bool) -> (Float, Float) {
            let ground = (world * s).rounded()
            // Someone standing still must stay put on the ground while the camera
            // settles. Someone walking along with it must stay put in the view.
            return (ground, still ? ground + ((player - world) * s).rounded() : (player * s).rounded())
        }
        let x = place(o.world.x, o.player.x, still: player.pos.x == previousPlayerPos.x)
        let y = place(o.world.y, o.player.y, still: player.pos.y == previousPlayerPos.y)
        return (Vec2(x.0, y.0), Vec2(x.1, y.1))
    }

    /// The view flattened to one image at whole-pixel positions, for captures and tests.
    public func snapshot() -> [UInt32] {
        var out = [UInt32](repeating: 0xFF00_0000, count: viewWidth * viewHeight)
        let o = layerOffsets(blend: 1)
        for (layer, offset) in [(layers.back, o.world), (layers.player, o.player), (layers.front, o.world)] {
            let dx = Int(offset.x.rounded()), dy = Int(offset.y.rounded())
            for y in max(0, dy)..<min(viewHeight, layers.layerHeight + dy) {
                for x in max(0, dx)..<min(viewWidth, layers.layerWidth + dx) {
                    let c = layer[(y - dy) * layers.layerWidth + x - dx]
                    if c != 0 { out[y * viewWidth + x] = blend(c, over: out[y * viewWidth + x]) }
                }
            }
        }
        for i in out.indices where layers.ui[i] != 0 { out[i] = layers.ui[i] }
        return out
    }

    private func blend(_ top: UInt32, over under: UInt32) -> UInt32 {
        let a = top >> 24
        if a == 255 { return top }
        func mix(_ shift: UInt32) -> UInt32 { ((((top >> shift) & 255) * a + ((under >> shift) & 255) * (255 - a)) / 255) << shift }
        return 0xFF00_0000 | mix(16) | mix(8) | mix(0)
    }
}
