/// Trees, houses, lamps and everything else that stays where it is, and the
/// light, shadow and smoke that comes from it.
extension Game {
    /// The picture for a prop that stands upright, and whether it is mirrored.
    private func look(_ p: Prop) -> (sprite: Sprite, flip: Bool)? {
        func pick(_ set: [Sprite], flips: Bool = true) -> (Sprite, Bool) { (set[p.look % set.count], flips && p.look & 64 != 0) }
        switch p.kind {
        // Foliage and stone are lit from the left, so only shapeless things flip.
        case .tree: return pick(Scenery.trees[p.biome]!, flips: false)
        case .rock: return pick(Scenery.rocks[p.biome]!, flips: false)
        case .bush: return pick(Scenery.bushes[p.biome]!, flips: false)
        case .tallGrass: return p.active ? (Scenery.tallGrass[p.biome]![p.grassLook], p.look & 64 != 0) : nil
        case .reeds: return pick(Scenery.reeds)
        case .stump: return (Scenery.stump, false)
        case .wall: return (Scenery.walls[p.variant], false)
        case .gate: return p.active ? (Scenery.gate, false) : nil
        case .torch: return (Scenery.torch, false)
        case .lamp: return (Scenery.lamp, false)
        case .clutter: return pick(Scenery.clutter, flips: false)
        case .ruin: return pick(Scenery.ruins, flips: false)
        case .ember: return (Scenery.embers[p.biome]!, false)
        case .house: return (Scenery.houses[p.variant].sprite, false)
        case .greatLantern: return (Scenery.greatLantern, false)
        case .pedestal: return (Scenery.pedestal, false)
        case .sign: return (Scenery.sign, false)
        case .chest: return (p.active ? Scenery.chest : Scenery.chestOpen, false)
        case .flower, .litter, .floating: return nil
        }
    }

    /// How brightly a path lamp burns. Each is lit at its own moment around dusk.
    private func lampLevel(_ p: Prop) -> Float {
        let delay = Float(p.look % 97) / 97 * 0.05
        let dusk = smoothstep(0.70 + delay, 0.708 + delay, clock), dawn = 1 - smoothstep(0.25 + delay, 0.258 + delay, clock)
        return max(dusk, dawn, p.biome == .fen ? 0.8 : 0)
    }

    private func flicker(_ seed: Int) -> Float {
        let t = Float(tick), s = Float(seed % 628)
        return 1 + sin(t * 0.13 + s) * 0.025 + sin(t * 0.31 + s * 2.3) * 0.02 + sin(t * 0.57 + s * 0.7) * 0.012
    }

    /// What a prop does to the light around it, whether or not it is in view itself.
    func emit(_ p: Prop, _ id: Int, _ cx: Int, _ cy: Int) {
        let foot = Vec2(Float(p.tile.x * 16 + 8), Float(p.tile.y * 16 + 14))
        let x = p.tile.x * 16 + 8 - cx, y = p.tile.y * 16 + 16 - cy
        func glow(_ dx: Float, _ dy: Float, _ radius: Float, _ color: RGB, _ strength: Float) {
            let f = flicker(id)
            lights.append(Light(pos: foot + Vec2(dx, dy), radius: radius * f, color: color, strength: strength * f))
        }
        func block(_ radius: Float, dy: Float = -4) { occluders.append(Occluder(pos: foot + Vec2(0, dy), radius: radius)) }

        if let (s, flip) = look(p), p.kind != .gate, p.kind != .reeds {
            switch p.kind {
            case .house: lighting.cast(s, left: Float(x + 24 - s.width / 2), base: Float(y + 14), sky: sky)
            case .greatLantern: lighting.cast(s, left: Float(x - 17), base: Float(y), sky: sky)
            default: lighting.cast(s, left: Float(x - s.width / 2), base: Float(y - 2), flip: flip, sky: sky)
            }
            let spot = switch p.kind {
            case .pedestal: 11
            case .tree: 10
            case .rock: 11
            case .bush, .stump, .chest, .clutter, .ruin: 8
            case .tallGrass, .ember: 6
            case .sign, .lamp, .torch: 4
            default: 0
            }
            if spot > 0 { lighting.contact(x, y - 2, spot, max(2, spot / 3)) }
        }
        switch p.kind {
        case .tree: block(p.look % 12 == 11 || p.look % 12 == 10 ? 2.5 : 4)
        case .rock, .ruin: block(6)
        case .clutter: block(6)
        case .wall: block(9, dy: -6)
        case .lamp:
            let level = lampLevel(p)
            if level > 0 { glow(0, 0, 84, Light.fire, 1.5 * level) }
        case .torch:
            if torchLit(p) { glow(0, -4, 70, Light.fire, 1.2) }
        case .ember:
            let colors: [RGB] = [RGB(1, 0.84, 0.42), Light.fire, Light.moss, Light.ice]
            let pulse = 1 + sin(Float(tick) * 0.02 + Float(p.look % 63)) * 0.15
            lights.append(Light(pos: foot + Vec2(0, 1), radius: 50, color: colors[p.biome.rawValue], strength: 0.95 * pulse))
            if p.biome == .autumn { smoke(Vec2(foot.x, foot.y - 12), seed: id, size: 0.6) }
        case .house:
            for dy in 0..<2 { for dx in 0..<4 { occluders.append(Occluder(pos: foot + Vec2(Float(dx * 16), Float(dy * 16 - 6)), radius: 9)) } }
            // The drawing starts 12 pixels left of `foot` and ends 18 below it.
            let house = Scenery.houses[p.variant]
            if ambient.g < 0.93 { for l in house.lights { glow(Float(l.x - 12), 22, 54, l.color, 1.15) } }
            if let from = house.smoke { smoke(foot + Vec2(Float(from.x - 12), Float(from.y + 18 - house.sprite.height)), seed: id, size: 1) }
        case .greatLantern:
            // The sun settles inside it, so its shadow narrows away as that comes near.
            let solid = phase == .kingFalls ? 1 - smoothstep(Float(Self.sunLeaves), Float(Self.sunLeaves + 25), Float(phaseTicks))
                : phase == .victory ? smoothstep(0, 30, Float(phaseTicks)) : 1
            if solid > 0 { block(11 * solid) }
            if lanternLit { glow(0, -4, 250, Light.lantern, 2.2) }
            else {
                let n = phase == .title ? 3 : player.embers.count
                if n > 0 { glow(0, -4, 40 + Float(n) * 18, Light.fire, 1.2) }
            }
        case .pedestal:
            block(9)
            if let s = world.shrines.first(where: { $0.center == p.tile }), !s.cleared {
                glow(0, -4, 66, Self.emberLight(p.biome), 1.4)
            }
        default: break
        }
    }

    static func emberLight(_ b: Biome) -> RGB { b == .fen ? Light.moss : b == .snow ? Light.ice : Light.fire }

    private func torchLit(_ p: Prop) -> Bool {
        world.shrines.indices.contains { i in
            let s = world.shrines[i]
            return s.center.distance(to: p.tile) < 8 && (s.cleared || activeShrine == i)
        }
    }

    /// Puffs that rise, spread and thin out. Their positions depend only on the tick.
    private func smoke(_ from: Vec2, seed: Int, size: Float) {
        for k in 0..<6 {
            let raw = Float(tick) * 0.0035 + Float(k) / 6 + Float(seed % 17) / 17
            let age = raw - raw.rounded(.down)
            let drift = Vec2(age * age * 26 + sin(age * 7 + Float(k)) * 2, -age * 38) * size
            lighting.addSmoke(from + drift, radius: (5 + age * 12) * size, density: 0.42 * (1 - age) * min(1, age * 7))
        }
    }

    /// Lily pads and ice drift a little where they lie.
    func drawFloating(_ p: Prop, _ cx: Int, _ cy: Int) {
        let phase = Float(p.look % 63), icy = p.biome == .snow
        let set = icy ? Scenery.floes : Scenery.lilies, s = set[p.look % set.count]
        let x = p.tile.x * 16 + Int((sin(Float(tick) * 0.012 + phase) * 1.6).rounded()) - cx
        let y = p.tile.y * 16 + 1 + Int((sin(Float(tick) * 0.019 + phase * 2) * 0.9).rounded()) - cy
        // Only over open water: the painted coastline wanders off the tile grid.
        for (dx, dy) in [(2, 2), (s.width - 3, 2), (2, s.height - 2), (s.width - 3, s.height - 2)] {
            let px = x + dx, py = y + dy
            if px >= 0, py >= 0, px < canvas.width, py < canvas.height, painter.depth[py * canvas.width + px] < 3 { return }
        }
        canvas.blit(s, x, y)
    }

    func drawProp(_ id: Int, _ cx: Int, _ cy: Int) {
        let p = world.props[id]
        guard let (s, flip) = look(p) else { return }
        let x = p.tile.x * 16 + 8 - cx, y = p.tile.y * 16 + 16 - cy
        canvas.stand(at: y - 2)
        defer { canvas.foot = Canvas.flat }
        func stand(dy: Int = 0, translucent: Bool = false) {
            mirror(s, x - s.width / 2, y + dy - 1, flip: flip, cx, cy)
            canvas.blit(s, x - s.width / 2, y - s.height + dy, flip: flip, translucent: translucent)
        }
        switch p.kind {
        case .tree:
            let dx = player.pos.x - (p.tile.center.x), dy = Float(p.tile.y * 16 + 14) - player.pos.y
            let hiding = playerVisible && abs(dx) < Float(s.width) / 2 && dy > 2 && dy < Float(s.height) - 4
            stand(translucent: hiding)
        case .tallGrass, .reeds:
            // The phase varies across the field, so gusts travel through it.
            var bend = sin(Float(tick) * 0.035 - Float(p.tile.x) * 0.5 - Float(p.tile.y) * 0.25) * 2
            // Blades lean out of the way of anyone walking through.
            let away = p.tile.center - player.pos
            if p.kind == .tallGrass && away.length < 15 { bend += (away.x < 0 ? -1 : 1) * (15 - away.length) * 0.4 }
            // `blit` bends by sprite height, and most grass is far shorter than its sprite.
            if p.kind == .tallGrass { bend *= 2.2 }
            if p.kind == .reeds { mirror(s, x - s.width / 2, y - 1, flip: flip, cx, cy) }
            // Off the tile grid by a few pixels, or fields would show rows.
            let dx = p.kind == .tallGrass ? p.look / 4 % 5 - 2 : 0, dy = p.kind == .tallGrass ? p.look / 512 % 5 - 1 : 0
            canvas.blit(s, x - s.width / 2 + dx, y - s.height + dy, flip: flip, bend: bend)
        case .gate: stand(dy: -1)
        case .torch:
            stand()
            if torchLit(p) { flame(x, y - 8, 1, seed: id) }
        case .lamp:
            stand()
            let level = lampLevel(p)
            if level > 0.4 {
                flame(x, y - 25, level > 0.9 ? 1 : 0, seed: id)
                if nearWater(x + cx, y + cy) { mirrorCanvas.glowing { $0.disc(x, y + 26, 3, Pal.index("O")); $0.disc(x, y + 25, 1, Pal.index("Y")) } }
            }
        case .house:
            canvas.stand(at: y + 14)
            mirror(s, x + 24 - s.width / 2, y + 15, cx, cy)
            canvas.blit(s, x + 24 - s.width / 2, y + 16 - s.height)
        case .greatLantern:
            canvas.stand(at: y)
            canvas.blit(s, x - 17, y - s.height + 2)
            if lanternLit { flame(x, y - 42, 3, seed: 1) }
            else if phase == .title || !player.embers.isEmpty { flame(x, y - 42, 1, seed: 1) }
        case .pedestal:
            stand()
            if let s = world.shrines.first(where: { $0.center == p.tile }), !s.cleared {
                let bob = Int((sin(Float(tick) * 0.05) * 2).rounded())
                canvas.glowing { $0.blit(ItemArt.ember, x - 6, y - 27 + bob, remap: ItemArt.emberTints[p.biome]) }
            }
        case .chest:
            stand(dy: -2)
            if p.active && (tick / 8 + id) % 14 == 0 { canvas.glowing { $0.disc(x + 3, y - 11, 1, Pal.white) } }
        default: stand()
        }
    }

    /// Little procedural fire: stacked discs that shrink and wobble upward.
    private func flame(_ x: Int, _ y: Int, _ size: Int, seed: Int) {
        canvas.glow = Pal.glowBit
        defer { canvas.glow = 0 }
        for (k, c) in Pal.ramp("oOyY").enumerated() {
            let r = size + 2 - k + (k == 0 ? 1 : 0)
            guard r >= 0 else { continue }
            let w = sin(Float(tick) * 0.24 + Float(k + seed)) * Float(k) * 0.5
            canvas.disc(x + Int(w.rounded()), y - k * 2 - size + (tick / 5 + seed + k) % 2, r, c)
        }
        canvas.set(x + (tick / 4 + seed) % 5 - 2, y - 9 - size * 2 - tick / 2 % 5, Pal.index("y"))
    }
}
