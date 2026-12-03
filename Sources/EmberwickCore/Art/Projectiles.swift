/// Things in flight. They are painted afresh for the way they fly, so that a
/// tail always points back to where it came from. `age` drives the flutter.
enum ProjectileArt {
    /// A small sun: white inside, with short flames licking around the rim.
    static func sun(radius: Float, age: Int) -> Sprite {
        let n = Int(radius * 2) + 14, c = Float(n) / 2 - 0.5, t = Float(age)
        var s = Sprite(width: n, height: n)
        let colors = Pal.ramp("WYyO")
        for y in 0..<n {
            for x in 0..<n {
                let dx = Float(x) - c, dy = Float(y) - c, a = atan2(dy, dx)
                let rim = radius + sin(a * 6 + t * 0.07) * 1.6 + sin(a * 9 - t * 0.11) * 1.1
                let d = (dx * dx + dy * dy).squareRoot() / rim
                if d < 1 { s[x, y] = colors[d < 0.55 ? 0 : d < 0.74 ? 1 : d < 0.88 ? 2 : 3] }
            }
        }
        return s.outlined(Pal.index("o"))
    }

    /// `s` burning up from the middle outward. At `t` 0 it is whole, at 1 nothing is left.
    static func burning(_ s: Sprite, _ t: Float) -> Sprite {
        var out = s
        let noise = Noise(seed: 61), cx = Float(s.width) / 2, cy = Float(s.height) / 2, hot = Pal.ramp("WYyOo")
        for y in 0..<s.height {
            for x in 0..<s.width where s[x, y] != 0 {
                let dx = (Float(x) - cx) / cx, dy = (Float(y) - cy) / cy
                let far = min(1, (dx * dx + dy * dy).squareRoot()) * 0.45 + noise.value(Float(x) * 0.3, Float(y) * 0.3) * 0.55
                // Each pixel catches fire once, glows for a while and is gone.
                let burnt = (t * 1.15 - 0.1 - far * 0.75) / 0.4
                if burnt >= 1 { out[x, y] = 0 }
                else if burnt > 0 { out[x, y] = hot[4 - min(4, Int(burnt * 5))] | Pal.glowBit }
            }
        }
        return out
    }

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

    /// Whatever it was before, the sword has turned it into cold light.
    static func returned(angle: Float, age: Int) -> Sprite { Scenery.recolor(fireball(angle: angle, age: age), cold) }
    private static let cold = Remap("roOyYW", "uUCiWW")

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
