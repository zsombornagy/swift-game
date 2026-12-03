/// Where everything important goes, decided before a single tile is laid.
///
/// Distances that grow with the island are worked out here and nowhere else.
/// Things with a size of their own, such as a shrine, a pond or the gap between
/// two lamps, are the same on every island, so they stay with the step that uses them.
struct Plan: Sendable {
    /// The island that all numbers were first tuned on.
    private static let modelShore: Float = 48

    let center: Tile
    /// From the middle to where the beach begins, on average.
    let shore: Float
    /// How many times as wide as the model island, and how many times the area.
    let scale: Float, area: Float
    /// The village and its meadow, before the other lands begin.
    let meadow: Float
    let shrines: [(biome: Biome, center: Tile)]
    let chests: Int, monsters: Int
    /// What the village charges, compared to the model island. There is more to earn on a larger one.
    let prices: Float

    init(seed: UInt64, size: Int) {
        var rng = RNG(seed: seed &* 0x2545_F491 &+ 77)
        center = Tile(size / 2, size / 2)
        // Open sea all around, wide enough that its end is never in view from the beach.
        shore = Float(size / 2 - 8)
        scale = shore / Self.modelShore
        area = scale * scale
        // The village does not grow, so its meadow grows more slowly than the rest.
        meadow = 19 + (shore - Self.modelShore) * 0.25
        // More to find on a larger island, but not so much more that money means nothing.
        chests = Int((9 * scale).rounded())
        monsters = Int(120 * area)
        // Much less than in step with the island: whoever cannot pay for the sword dies on the way to earning it.
        prices = 1 + (scale - 1) * 0.45

        let lands: [Biome] = [.autumn, .fen, .snow]
        let turn = rng.range(0, 2 * .pi), c = center, out = shore * 0.75
        shrines = lands.enumerated().map { k, land in
            let a = turn + Float(k) * 2 * .pi / Float(lands.count) + rng.range(-0.2, 0.2)
            return (land, Tile(c.x + Int((cos(a) * out).rounded()), c.y + Int((sin(a) * out).rounded())))
        }
    }
}
