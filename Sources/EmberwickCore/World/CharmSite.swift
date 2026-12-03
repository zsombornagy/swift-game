/// Something to wear, one at a time. Each gives something and costs something, so that none is simply the best.
enum Charm: Int, CaseIterable, Sendable {
    case feather, whirlwind, glassHeart

    var name: String {
        switch self {
        case .feather: "Feather"
        case .whirlwind: "Whirlwind"
        case .glassHeart: "Glass Heart"
        }
    }
    /// What it does, in one sentence.
    var effect: String {
        switch self {
        case .feather: "Your rolls go further and are ready again sooner, but you have one heart less."
        case .whirlwind: "Your sword gathers light twice as fast for a spin, but ordinary swings do not reach as far."
        case .glassHeart: "Everything you do hurts twice as much, but you only have half your hearts."
        }
    }
}

/// Where a charm lies: in a chest that thorns hold shut until a puzzle is solved or its guards are beaten.
struct CharmSite: Sendable {
    let charm: Charm
    /// The prop, and where it stands.
    let chest: Int
    let tile: Tile
    /// Nil if monsters guard it.
    var puzzle: StonePuzzle?
    /// The thorns have let go.
    var free = false
    /// How far they are out of the ground, 1 to 0.
    var thorns: Float = 1
    static let thornsSink: Float = 80
}

/// A walled room with stones to push onto the plates in its floor.
struct StonePuzzle: Sendable {
    struct Stone: Sendable {
        let prop: Int
        let home: Tile
        /// Where it slides from, as an offset from where it already counts as being, and for how many steps.
        var offset = Vec2.zero
        var left = 0, time = 1
        /// `blend` runs from the last step but one (0) to the last (1).
        func slide(_ blend: Float = 1) -> Vec2 { left == 0 ? .zero : offset * ((Float(left) - blend) / Float(time)) }
    }

    static let columns = 9, rows = 6
    /// Walls `#`, stones `o`, plates `x` and the chest `C`. Each can be solved in 10 to 12 pushes, which a test makes sure of.
    static let rooms = [
        ["....C....", ".........", "...o.o...", ".#...o.#.", "#xx....x.", "........."],
        ["....C....", "#..o....#", ".#.....#.", ".o.o.....", ".xx....x.", "........."],
        ["....C....", ".o...o...", "#o.x....#", "......x..", "...x.....", "........."],
    ]
    /// The columns of the way in, in the wall south of the last row.
    static let door = 3...5

    /// The top left tile inside the walls.
    let corner: Tile
    var stones: [Stone] = []
    var plates: [Tile] = []

    func contains(_ t: Tile) -> Bool { t.x >= corner.x && t.y >= corner.y && t.x < corner.x + Self.columns && t.y < corner.y + Self.rows }
    /// Whether `p` is in the room or within `margin` pixels of its outer walls.
    func near(_ p: Vec2, _ margin: Float) -> Bool {
        let x0 = Float((corner.x - 1) * tileSize), y0 = Float((corner.y - 1) * tileSize)
        let w = Float((Self.columns + 2) * tileSize), h = Float((Self.rows + 2) * tileSize)
        return p.x > x0 - margin && p.y > y0 - margin && p.x < x0 + w + margin && p.y < y0 + h + margin
    }
}
