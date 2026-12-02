/// The island before anyone lived there, and the paths across it.
extension WorldGenerator {
    /// Coast, lands and ponds.
    mutating func shapeLand() {
        let c = plan.center, size = world.size, k = 1 / plan.scale
        let angles = plan.shrines.map { (($0.center.center - c.center).angle, $0.biome) }
        for y in 0..<size {
            for x in 0..<size {
                let t = Tile(x, y), fx = Float(x), fy = Float(y)
                let dx = fx - Float(c.x), dy = fy - Float(c.y), r = (dx * dx + dy * dy).squareRoot()
                // Bays and headlands grow with the island. On a larger one there
                // are small ones as well, or its coast would look magnified.
                var wobble = (noise.fbm(fx * 0.06 * k, fy * 0.06 * k) - 0.5) * 22 * plan.scale
                if plan.scale > 1.2 { wobble += (noise.fbm(fx * 0.06 + 700, fy * 0.06) - 0.5) * 12 }
                // Mostly inward, so that the limit, which keeps a ring of sea inside
                // the map's edge, seldom shows as a piece of a perfect circle.
                let inward = 4 * plan.scale
                wobble += inward
                let d = max(r + wobble, r - 2)

                // The borders between the lands wander in the same way.
                var a = atan2(dy, dx) + (noise.fbm(fx * 0.08 * k + 50, fy * 0.08 * k) - 0.5) * 1.1
                if plan.scale > 1.2 { a += (noise.fbm(fx * 0.08 + 350, fy * 0.08) - 0.5) * 12 / max(12, r) }
                var land = Biome.meadow
                if d - inward >= plan.meadow {
                    var nearest = Float.infinity
                    for (angle, biome) in angles where abs(angleDelta(a, angle)) < nearest {
                        nearest = abs(angleDelta(a, angle))
                        land = biome
                    }
                }
                world.biome[t] = land
                if d > plan.shore + 3 {
                    world.ground[t] = .water
                    world.sea[t] = true
                } else if d > plan.shore {
                    world.ground[t] = land == .snow ? .snow : .sand
                } else {
                    let pond = noise.fbm(fx * 0.11 + 200, fy * 0.11 + 90)
                    world.ground[t] = pond > (land == .fen ? 0.60 : 0.71) ? .water : land.ground
                }
            }
        }
    }

    /// Level ground for the village and the shrines.
    mutating func clearGround() {
        for (t, d) in disc(plan.center, 10.5) {
            world.ground[t] = d < 3.4 ? .path : .meadow
            world.biome[t] = .meadow
            if d < 7 { reserved[t] = true }
        }
        for s in plan.shrines {
            for (t, d) in disc(s.center, 10) {
                world.biome[t] = s.biome
                world.ground[t] = d < Shrine.radius + 1 ? .stone : s.biome.ground
                if d < 9 { reserved[t] = true }
            }
        }
    }

    /// Winding paths from the village to each shrine, with bridges over water.
    mutating func carvePaths() {
        var rng = random(.paths)
        for s in plan.shrines {
            let from = Vec2(Float(plan.center.x) + 0.5, Float(plan.center.y) + 0.5)
            let to = Vec2(Float(s.center.x) + 0.5, Float(s.center.y) + 0.5)
            let length = from.distance(to: to), side = (to - from).normalized.perpendicular, phase = rng.range(0, 100)
            // A longer path has more bends, and somewhat wider ones.
            let bends = length / 9, width = 18 * plan.scale.squareRoot(), steps = Int(length * 5.5)
            for k in 0...steps {
                let t = Float(k) / Float(steps)
                let sway = (noise.value(phase + t * bends, 3.7) - 0.5) * width * sin(min(1, t * 1.25) * .pi)
                let p = from + (to - from) * t + side * sway
                for (q, _) in disc(Tile(Int(p.x.rounded(.down)), Int(p.y.rounded(.down))), 1.3) {
                    reserved[q] = true
                    let g = world.ground[q]
                    if g != .stone { world.ground[q] = g == .water || g == .plank ? .plank : .path }
                }
            }
        }
    }
}
