/// Things in flight. They are painted afresh for the way they fly, so that a
/// tail always points back to where it came from. `age` drives the flutter.
enum ProjectileArt {
    private static let fire = Pal.ramp("oOyYW")
    private static let hush = Pal.ramp("pvVW")

    /// Calls `color` for every pixel of a square, with `along` running the way of
    /// flight and `across` to its right. 0 leaves a pixel empty.
    private static func paint(_ size: Int, _ angle: Float, outline: Character, _ color: (_ along: Float, _ across: Float) -> UInt8) -> Sprite {
        var s = Sprite(width: size, height: size)
        let c = cos(angle), n = sin(angle), middle = size / 2
        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) {
                let dx = Float(x - middle), dy = Float(y - middle)
                s[x, y] = color(dx * c + dy * n, dy * c - dx * n)
            }
        }
        return s.outlined(Pal.index(outline))
    }

    /// Half the width of a drop: round in front, drawn out to a point behind.
    private static func drop(_ along: Float, radius: Float, tail: Float) -> Float {
        if along >= 0 { return max(0, radius * radius - along * along).squareRoot() }
        let left = 1 + along / tail
        return left <= 0 ? 0 : radius * left
    }

    static func fireball(angle: Float, age: Int) -> Sprite {
        let t = Float(age)
        return paint(38, angle, outline: "r") { along, across in
            let back = max(0, -along) / 15
            let wide = drop(along, radius: 4.4, tail: 15)
            let off = abs(across - sin(along * 0.6 + t * 0.45) * back * 2.2)
            guard wide > 0.4, off < wide else { return 0 }
            let heat = 1.12 - off / wide * 0.8 - back * 1.2 - max(0, 1 - along / 2) * 0.06
            return fire[clamp(Int(heat * 4.4), 0, 4)]
        }
    }

    static func darkOrb(angle: Float, age: Int) -> Sprite {
        let t = Float(age)
        return paint(34, angle, outline: "K") { along, across in
            let d = (along * along + across * across).squareRoot()
            if d < 5.2 {
                // Two arms wind inward, dark between them.
                let arm = cos(2 * atan2(across, along) + d * 1.25 + t * 0.22)
                if d > 4.1 { return hush[arm > 0.3 ? 3 : 2] }
                return arm > 0.45 ? hush[2] : arm > -0.1 ? hush[1] : Pal.ink
            }
            let back = max(0, -along) / 13
            let off = abs(across - sin(along * 0.55 + t * 0.3) * back * 2.6)
            guard along < 0, off < drop(along, radius: 4.6, tail: 13) else { return 0 }
            return hush[back < 0.55 && off < 1.6 ? 1 : 0]
        }
    }

    /// `strength` falls from 1 to 0 as the wave burns out.
    static func flameWave(angle: Float, age: Int, strength: Float) -> Sprite {
        let t = Float(age), reach: Float = 14, spread: Float = 1.12
        return paint(44, angle, outline: "r") { along, across in
            // The arc is centered a little behind the middle.
            let u = along + 10, r = (u * u + across * across).squareRoot()
            guard r <= reach, r > 2, u > 0 else { return 0 }
            let side = atan2(across, u) / spread
            guard abs(side) < 1 else { return 0 }
            // Tongues of flame trail behind the edge.
            let tongue = 1 + 0.35 * sin(side * 11 + t * 0.5) + 0.15 * sin(side * 23 - t * 0.7)
            let thick = 8.5 * (1 - side * side) * tongue * (0.3 + 0.7 * strength)
            let depth = (reach - r) / max(0.8, thick)
            guard depth < 1 else { return 0 }
            return fire[clamp(Int((1 - depth) * 5.2), 0, 4)]
        }
    }
}
