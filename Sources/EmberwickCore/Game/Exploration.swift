/// Remembers which parts of the island the player has seen. The map shows only those.
extension Game {
    /// In tiles, give or take a little, so that the edge looks like a coast and
    /// not like a row of circles. It does not depend on the size of the window.
    static let sight: Float = 17, sightWobble: Float = 7

    func explore() {
        let here = Tile(player.pos)
        guard here != exploredFrom else { return }
        exploredFrom = here
        uncover(here, Self.sight)
    }

    /// Whoever wakes in the village knows the land around it.
    func exploreHome() { uncover(world.village, max(Self.sight, world.plan.meadow * 0.6)) }

    private func uncover(_ here: Tile, _ radius: Float) {
        let reach = Int(radius + Self.sightWobble / 2) + 1
        for y in (here.y - reach)...(here.y + reach) {
            for x in (here.x - reach)...(here.x + reach) {
                let t = Tile(x, y)
                guard explored.contains(t), !explored[t] else { continue }
                let wobble = (Self.sightEdge.value(Float(x) * 0.16, Float(y) * 0.16) - 0.5) * Self.sightWobble
                if t.distance(to: here) < radius + wobble { explored[t] = true }
            }
        }
    }
    private static let sightEdge = Noise(seed: 407)

    func found(_ s: Shrine) -> Bool { s.cleared || explored[s.center] }
}
