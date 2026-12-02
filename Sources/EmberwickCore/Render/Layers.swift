/// Finished ARGB images, back to front. The first three are
/// `layerWidth` x `layerHeight`; the interface is `width` x `height`.
public struct Layers: Sendable {
    public internal(set) var back = [UInt32](repeating: 0, count: Game.layerWidth * Game.layerHeight)
    public internal(set) var player = [UInt32](repeating: 0, count: Game.layerWidth * Game.layerHeight)
    public internal(set) var front = [UInt32](repeating: 0, count: Game.layerWidth * Game.layerHeight)
    public internal(set) var ui = [UInt32](repeating: 0, count: Game.width * Game.height)
}

extension Game {
    /// Where to place the layers, in fractional game pixels from the top left
    /// of the view. `blend` runs from the previous step (0) to the latest (1),
    /// which keeps scrolling smooth at any refresh rate. The player has an
    /// offset of their own, so they glide instead of wobbling against the camera.
    public func layerOffsets(blend: Float) -> (world: Vec2, player: Vec2) {
        let view = previousCamera + (camera - previousCamera) * blend - Vec2(Float(Game.width / 2), Float(Game.height / 2))
        // The layers only overhang the view by so much.
        let slack = Float(Game.margin)
        let world = Vec2(clamp(Float(layerOrigin.x) - view.x, -2 * slack, 0), clamp(Float(layerOrigin.y) - view.y, -2 * slack, 0))
        let p = previousPlayerPos + (player.pos - previousPlayerPos) * blend
        return (world, world + p - Vec2(Float(playerPixel.x), Float(playerPixel.y)))
    }

    /// The view flattened to one image at whole-pixel positions, for captures and tests.
    public func snapshot() -> [UInt32] {
        var out = [UInt32](repeating: 0xFF00_0000, count: Game.width * Game.height)
        let o = layerOffsets(blend: 1)
        for (layer, offset) in [(layers.back, o.world), (layers.player, o.player), (layers.front, o.world)] {
            let dx = Int(offset.x.rounded()), dy = Int(offset.y.rounded())
            for y in max(0, dy)..<min(Game.height, Game.layerHeight + dy) {
                for x in max(0, dx)..<min(Game.width, Game.layerWidth + dx) {
                    let c = layer[(y - dy) * Game.layerWidth + x - dx]
                    if c != 0 { out[y * Game.width + x] = blend(c, over: out[y * Game.width + x]) }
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
