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
            let way = (0...steps).map { k -> Vec2 in
                let t = Float(k) / Float(steps)
                let sway = (noise.value(phase + t * bends, 3.7) - 0.5) * width * sin(min(1, t * 1.25) * .pi)
                return from + (to - from) * t + side * sway
            }
            lay(way)
        }
    }

    /// Follows the way over land and bridges the water on it. Puddles, and water it only touches with its side, are filled in.
    private mutating func lay(_ way: [Vec2]) {
        // Laying a path changes the ground just ahead of it, so look first.
        let wet = way.map { world.ground(Tile(tile: $0)) == .water }
        var k = 0, built: [Bridge] = []
        while k < way.count {
            if wet[k], let (bridge, next) = span(way, wet, from: k) {
                // The bridge is straight and the way is not, so the path leads up to it on either side.
                let first = bridge.middle(-0.5), last = bridge.middle(Float(bridge.length) + 0.5)
                let turned = way[k].distance(to: first) > way[k].distance(to: last)
                walk(way[max(0, k - 1)], turned ? last : first)
                walk(turned ? first : last, way[next])
                built.append(bridge)
                k = next
            } else {
                tread(way[k])
                k += 1
            }
        }
        for b in built { build(b) }
    }

    private mutating func walk(_ a: Vec2, _ b: Vec2) {
        let n = max(1, Int(a.distance(to: b) * 4))
        for k in 0...n { tread(a + (b - a) * (Float(k) / Float(n))) }
    }

    private mutating func tread(_ p: Vec2) {
        for (q, _) in disc(Tile(tile: p), 1.3) {
            reserved[q] = true
            if world.ground[q] != .stone && world.ground[q] != .plank { world.ground[q] = .path }
        }
    }

    /// A bridge for the water that starts at `k`, and where the way goes on after it.
    private func span(_ way: [Vec2], _ wet: [Bool], from k: Int) -> (Bridge, next: Int)? {
        // A spit of land in the middle is not worth getting off for.
        var end = k, j = k
        while j < way.count && way[j].distance(to: way[end]) < 3 {
            if wet[j] { end = j }
            j += 1
        }
        let a = way[k], b = way[end], next = end + 1
        guard next < way.count, a.distance(to: b) > 1.5 else { return nil }
        let eastWest = abs(b.x - a.x) >= abs(b.y - a.y)
        func whole(_ v: Float) -> Int { Int(v.rounded(.down)) }
        let start = whole(eastWest ? min(a.x, b.x) : min(a.y, b.y)) - 1, stop = whole(eastWest ? max(a.x, b.x) : max(a.y, b.y)) + 1
        let across = whole((eastWest ? a.y + b.y : a.x + b.x) / 2 + 0.5) - Bridge.width / 2
        let length = (stop - start + 2) / 2 * 2, tile = eastWest ? Tile(start, across) : Tile(across, start)
        let bridge = Bridge(tile: tile, length: length, eastWest: eastWest, land: world.biome(Tile(tile: (a + b) * 0.5)))
        // Not into the village, a shrine or another path.
        for i in -1...length {
            for c in 0..<Bridge.width {
                let t = bridge.at(i, c)
                guard t.distance(to: plan.center) > 12, !nearShrine(t, 11), world.ground(t) != .plank else { return nil }
            }
        }
        return (bridge, next)
    }

    private mutating func build(_ b: Bridge) {
        world.bridges.append(b)
        for i in 0..<b.length {
            for c in 0..<Bridge.width {
                world.ground[b.at(i, c)] = .plank
                reserved[b.at(i, c)] = true
            }
            // Open water on both sides, also where the way only followed a shore.
            guard i > 0 && i < b.length - 1 else { continue }
            // Each shore bends in its own way, and both close in toward the ends.
            let room = min(i, b.length - 1 - i)
            for (side, way) in [(0, -1), (Bridge.width - 1, 1)] {
                let wide = min(room, 1 + Int(noise.value(Float(b.tile.x + i) * 0.6, Float(b.tile.y + side * 40)) * 3.2))
                for c in 1...wide {
                    let t = b.at(i, side + c * way)
                    if world.contains(t) && !reserved[t] { world.ground[t] = .water }
                }
            }
        }
    }
}

private extension Bridge {
    /// The middle of the deck, `along` tiles from its start, in tiles.
    func middle(_ along: Float) -> Vec2 {
        let half = Float(Self.width) / 2
        return Vec2(Float(tile.x), Float(tile.y)) + (eastWest ? Vec2(along, half) : Vec2(half, along))
    }
}

private extension Tile {
    /// From a position in tiles, not in pixels.
    init(tile p: Vec2) { self.init(Int(p.x.rounded(.down)), Int(p.y.rounded(.down))) }
}
