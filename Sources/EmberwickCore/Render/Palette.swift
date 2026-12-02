/// Everything in the game is drawn with palette indices, never RGB. Each color
/// also has a one-character key so sprites can be written as text.
enum Pal {
    typealias Index = UInt8

    private static let table: [(Character, UInt32)] = [
        (".", 0x000000),  // transparent
        // Ink, stone and white
        ("K", 0x1A1423), ("k", 0x3A2B45), ("n", 0x5D4A66), ("N", 0x8B7A8E),
        ("s", 0xB8AFB4), ("S", 0xE4DDD6), ("W", 0xFDF8EC),
        // Skin
        ("f", 0xC98A62), ("F", 0xF0BD8C),
        // Wood
        ("d", 0x4B2A2A), ("b", 0x74432F), ("B", 0xA3683F), ("t", 0xCF9A5B), ("T", 0xEBC98A),
        // Red
        ("r", 0x7E1F3A), ("R", 0xC23A44), ("P", 0xEF7160),
        // Fire
        ("o", 0xD9622B), ("O", 0xF59B3A), ("y", 0xFFD15C), ("Y", 0xFFF0A6),
        // Foliage
        ("g", 0x1F3B3A), ("G", 0x2F6142), ("h", 0x4C8A45), ("w", 0x659C48), ("H", 0x84B24E), ("l", 0xB7D160),
        // Blue
        ("u", 0x232A5C), ("U", 0x2F4F93), ("c", 0x3D82B8), ("C", 0x63BFD0), ("i", 0xB0ECDF),
        // Magic
        ("p", 0x5A2C6E), ("v", 0x8F45A0), ("V", 0xCF7AC8),
        // Fen
        ("m", 0x2E4038), ("M", 0x47593D), ("q", 0x5F7045), ("Q", 0x84904F),
        // Snow
        ("x", 0x8FA9C9), ("X", 0xC3D6E6), ("Z", 0xE6F0F4),
        // Autumn ground
        ("a", 0x9C6536), ("A", 0xBB8040), ("e", 0xD3A250),
        // Sand
        ("j", 0xDDBB7C), ("J", 0xEFD59A),
        // Water. The last four are cycled at runtime to animate it.
        ("1", 0x2C5590), ("0", 0x336AA4), ("2", 0x356BA6), ("3", 0x3A74AD), ("4", 0x3F7CB3), ("5", 0x4A8DBE),
    ]

    static let count = table.count
    /// There are fewer than 64 colors, so the top two bits of a pixel are free.
    /// A shaded pixel is darker; index 0 with the shade bit is a bare shadow.
    static let shadeBit: Index = 0x80, translucentBit: Index = 0x40, colorMask: Index = 0x3F
    static let baseRGB: [UInt32] = table.map { $0.1 }
    private static let byKey: [Character: Index] = {
        precondition(table.count <= 64, "the palette no longer fits beside the flag bits")
        var d: [Character: Index] = [:]
        for (i, e) in table.enumerated() {
            precondition(d.updateValue(Index(i), forKey: e.0) == nil, "duplicate palette key \(e.0)")
        }
        return d
    }()

    static func index(_ c: Character) -> Index {
        guard let i = byKey[c] else { preconditionFailure("no palette color '\(c)'") }
        return i
    }
    static func ramp(_ s: String) -> [Index] { s.map(index) }

    static let ink = index("K"), white = index("W"), dusk = index("k")
    static let waterCycle = ramp("2345")

    /// Base colors with the water entries rotated for this tick.
    static func cycled(tick: Int) -> [UInt32] {
        var out = baseRGB
        let n = waterCycle.count
        let shift = (tick / 14) % n
        for i in 0..<n { out[Int(waterCycle[i])] = baseRGB[Int(waterCycle[(i + shift) % n])] }
        return out
    }
}

/// Maps one palette to another: recolors a sprite without redrawing it.
struct Remap: Sendable {
    let map: [UInt8]
    init(_ from: String, _ to: String) {
        var m = (0..<Pal.count).map { UInt8($0) }
        for (a, b) in zip(Pal.ramp(from), Pal.ramp(to)) { m[Int(a)] = b }
        map = m
    }
    /// Every opaque color becomes `c`: hit flashes and silhouettes.
    init(solid c: Character) {
        map = (0..<Pal.count).map { $0 == 0 ? 0 : Pal.index(c) }
    }
    static let flash = Remap(solid: "W")
    static let frozen = Remap("rRPoOyYpvVhwHGgnNsMqQkdbBtT", "UcCcCiZUcCcCCUuUCiUcCuuUcCi")
}
