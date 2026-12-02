/// One value for every tile of a square map.
struct Grid<Element> {
    let size: Int
    private(set) var cells: [Element]

    init(size: Int, repeating value: Element) {
        self.size = size
        cells = [Element](repeating: value, count: size * size)
    }

    @inline(__always) func contains(_ t: Tile) -> Bool { t.x >= 0 && t.y >= 0 && t.x < size && t.y < size }

    /// The tile has to be on the map.
    @inline(__always) subscript(_ t: Tile) -> Element {
        get { cells[t.y * size + t.x] }
        set { cells[t.y * size + t.x] = newValue }
    }

    /// Every tile, row by row.
    func forEachTile(_ body: (Tile) -> Void) {
        for y in 0..<size { for x in 0..<size { body(Tile(x, y)) } }
    }
}

extension Grid: Sendable where Element: Sendable {}
extension Grid: Equatable where Element: Equatable {}

/// Keeps things of one kind apart. However many there are, it only ever looks
/// at those nearby.
struct Spacing {
    private let gap: Float, cell: Int
    private var buckets: Grid<[Tile]>

    init(_ gap: Float, size: Int) {
        self.gap = gap
        cell = max(1, Int(gap.rounded(.up)))
        buckets = Grid(size: size / cell + 1, repeating: [])
    }

    func allows(_ t: Tile) -> Bool {
        for dy in -1...1 {
            for dx in -1...1 {
                let b = Tile(t.x / cell + dx, t.y / cell + dy)
                if buckets.contains(b), buckets[b].contains(where: { $0.distance(to: t) <= gap }) { return false }
            }
        }
        return true
    }

    mutating func add(_ t: Tile) { buckets[Tile(t.x / cell, t.y / cell)].append(t) }
}
