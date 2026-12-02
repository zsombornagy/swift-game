/// Draws the current state of a `Game`. Nothing here feeds back into the
/// simulation, so tests can skip rendering entirely.
extension Game {
    private enum Drawable { case prop(Int), enemy(Int), npc(Int), pickup(Int), player }

    public func render() {
        ui.clear()
        worldDim = 0
        let cx = Int(camera.x.rounded(.down)) - Game.width / 2 - Game.margin
        let cy = Int(camera.y.rounded(.down)) - Game.height / 2 - Game.margin
        layerOrigin = (cx, cy)
        playerPixel = (Int(player.pos.x.rounded()), Int(player.pos.y.rounded()))

        sky = Sky(clock: clock, ambient: ambient, gloom: gloom)
        lighting.begin(originX: cx, originY: cy)
        atmosphere.update(world, sky: sky, tick: tick, originX: cx, originY: cy)
        lights.removeAll(keepingCapacity: true)
        occluders.removeAll(keepingCapacity: true)

        canvas.clear(Pal.water)
        playerCanvas.clear()
        frontCanvas.clear()
        mirrorCanvas.clear()
        painter.draw(world, into: &canvas, camX: cx, camY: cy)
        drawScene(cx, cy)
        // Everything from here on belongs to the front layer.
        swap(&canvas, &frontCanvas)
        drawProjectiles(cx, cy)
        drawParticles(cx, cy)
        drawWeather(cx, cy)
        drawPrompt(cx, cy)
        swap(&canvas, &frontCanvas)

        switch phase {
        case .title: drawTitle()
        case .victory: drawVictory()
        default:
            drawHUD()
            if phase == .dialogue { drawDialogue() }
            if phase == .map { drawMap() }
            if phase == .paused { drawPause() }
            if phase == .dead { drawDeath() }
        }

        for l in lights { lighting.add(l, occluders: occluders) }
        lighting.finish()
        compositor.sky = sky
        compositor.tick = tick
        compositor.water.begin(tick: tick, sky: sky)
        compositor.filter = RGB.mix(RGB(1, 1, 1), RGB(0.14, 0.11, 0.22), worldDim).simd
        if player.hurtFlash > 4 { compositor.filter *= SIMD4(1.15, 0.72, 0.72, 1) }
        compositor.resolve(canvas, lighting: lighting, air: atmosphere.air, depth: painter.depth, mirror: mirrorCanvas, into: &layers.back)
        compositor.resolve(playerCanvas, lighting: lighting, air: atmosphere.air, into: &layers.player)
        if phase != .title && phase != .dead {
            compositor.resolvePlayerShadow(lighting: lighting, ground: canvas, into: &layers.player)
        }
        compositor.resolve(frontCanvas, lighting: lighting, air: atmosphere.air, into: &layers.front)
        for i in ui.pixels.indices {
            let c = Int(ui.pixels[i])
            layers.ui[i] = c == 0 ? 0 : 0xFF00_0000 | Pal.baseRGB[c]
        }
    }

    /// The title screen is always at nightfall.
    private var clock: Float { phase == .title ? 0.87 : timeOfDay }

    // MARK: - World

    private func drawScene(_ cx: Int, _ cy: Int) {
        var list: [(y: Float, what: Drawable)] = []
        let x0 = cx / tileSize - 5, x1 = (cx + Game.layerWidth) / tileSize + 2
        let y0 = cy / tileSize - 2, y1 = (cy + Game.layerHeight) / tileSize + 4
        // Lamps and tall things far outside the view still throw light and shadow into it.
        let reach = 13
        for y in (y0 - 8)...(y1 + 8) {
            for x in (x0 - reach + 5)...(x1 + reach) {
                guard let id = world.prop(Tile(x, y)) else { continue }
                let p = world.props[id]
                guard p.tile == Tile(x, y) else { continue }
                emit(p, id, cx, cy)
                guard x >= x0, x <= x1, y >= y0, y <= y1 else { continue }
                switch p.kind {
                case .flower:
                    let s = p.biome == .autumn || p.biome == .fen ? Scenery.mushrooms : Scenery.flowers[p.look % 12]
                    if p.biome != .snow || p.variant == 0 { canvas.blit(s, x * 16 - cx, y * 16 + 3 - cy, flip: p.look & 64 != 0) }
                case .litter:
                    let set = Scenery.litter[p.biome]!, s = set[p.look % set.count]
                    let left = x * 16 + 8 - s.width / 2 - cx + p.look / 8 % 5 - 2, bottom = y * 16 + 13 - cy
                    lighting.contact(left + s.width / 2, bottom - 1, s.width / 2, 2)
                    canvas.blit(s, left, bottom - s.height, flip: p.look & 64 != 0)
                case .floating: drawFloating(p, cx, cy)
                case .tallGrass where !p.active:
                    canvas.blit(Scenery.stubble[p.biome]!, x * 16 - 1 - cx, y * 16 + 6 - cy, flip: p.look & 64 != 0)
                default:
                    list.append((p.kind == .house ? Float(y + 2) * 16 : Float(y + 1) * 16 - 2, .prop(id)))
                }
            }
        }
        for i in enemies.indices {
            // The king floats above the rooftops; hiding behind one is unfair.
            list.append((enemies[i].pos.y + (enemies[i].kind == .king ? 64 : 0), .enemy(i)))
        }
        if !bossActive { for i in npcs.indices { list.append((npcs[i].pos.y, .npc(i))) } }
        for i in pickups.indices { list.append((pickups[i].pos.y, .pickup(i))) }
        let present = phase != .title && phase != .dead
        if present { list.append((player.pos.y, .player)) }
        list.sort { $0.y < $1.y }
        // Once the player is drawn, anything nearer goes on the front layer.
        var inFront = false
        var prompted: Int?
        if phase == .playing, case .npc(let i) = interactTarget { prompted = i }
        for d in list {
            switch d.what {
            case .prop(let i): drawProp(i, cx, cy)
            case .enemy(let i): drawEnemy(enemies[i], cx, cy)
            case .npc(let i): drawNPC(npcs[i], cx, cy, prompted: prompted == i)
            case .pickup(let i): drawPickup(pickups[i], cx, cy)
            case .player:
                swap(&canvas, &playerCanvas)
                drawPlayer(cx, cy)
                swap(&canvas, &playerCanvas)
                swap(&canvas, &frontCanvas)
                inFront = true
            }
        }
        if inFront { swap(&canvas, &frontCanvas) }
        if present {
            let breath = sin(Float(tick) * 0.03) * 1.5 + sin(Float(tick) * 0.23) * 0.5
            lights.append(Light(pos: player.pos + Vec2(0, -1), radius: player.lightRadius * 1.25 + breath, color: Light.lantern,
                                strength: 1.7, casts: ambient.g < 0.93))
        }
    }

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
        case .house: return (Scenery.houses[p.variant], false)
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
    private func emit(_ p: Prop, _ id: Int, _ cx: Int, _ cy: Int) {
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
            if ambient.g < 0.93 { for wx in [3, 44] as [Float] { glow(wx, 22, 54, Light.window, 1.15) } }
            if p.variant != 2 { smoke(foot + Vec2(44, -50), seed: id, size: 1) }
        case .greatLantern:
            block(11)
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

    private func nearWater(_ x: Int, _ y: Int) -> Bool {
        world.ground(Tile(x >> 4, (y + 6) >> 4)) == .water || world.ground(Tile(x >> 4, (y + 20) >> 4)) == .water
    }

    private func mirror(_ s: Sprite, _ left: Int, _ base: Int, flip: Bool = false, remap: Remap? = nil, _ cx: Int, _ cy: Int) {
        guard base < Game.layerHeight, base + s.height > 0, nearWater(left + s.width / 2 + cx, base + cy) else { return }
        mirrorCanvas.mirror(s, left, base, flip: flip, remap: remap, tick: tick, worldY: base + cy)
    }

    /// Lily pads and ice drift a little where they lie.
    private func drawFloating(_ p: Prop, _ cx: Int, _ cy: Int) {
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

    private func drawProp(_ id: Int, _ cx: Int, _ cy: Int) {
        let p = world.props[id]
        guard let (s, flip) = look(p) else { return }
        let x = p.tile.x * 16 + 8 - cx, y = p.tile.y * 16 + 16 - cy
        canvas.foot = Int16(clamp(y - 2, -2000, 2000))
        defer { canvas.foot = Canvas.flat }
        func stand(dy: Int = 0, translucent: Bool = false) {
            mirror(s, x - s.width / 2, y + dy - 1, flip: flip, cx, cy)
            canvas.blit(s, x - s.width / 2, y - s.height + dy, flip: flip, translucent: translucent)
        }
        switch p.kind {
        case .tree:
            let dx = player.pos.x - (p.tile.center.x), dy = Float(p.tile.y * 16 + 14) - player.pos.y
            let hiding = phase != .title && phase != .dead && abs(dx) < Float(s.width) / 2 && dy > 2 && dy < Float(s.height) - 4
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
            canvas.foot = Int16(clamp(y + 14, -2000, 2000))
            mirror(s, x + 24 - s.width / 2, y + 15, cx, cy)
            canvas.blit(s, x + 24 - s.width / 2, y + 16 - s.height)
        case .greatLantern:
            canvas.foot = Int16(clamp(y, -2000, 2000))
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

    private func drawPlayer(_ cx: Int, _ cy: Int) {
        let x = Int(player.pos.x.rounded()) - cx, y = Int(player.pos.y.rounded()) - cy
        canvas.foot = Int16(y)
        lighting.contact(x, y, 7, 2, byPlayer: true)
        if player.roll > 0 { return drawRoll(x, y) }
        if let b = player.holding {
            let bob = Int((sin(Float(tick) * 0.07) * 1.5).rounded())
            canvas.blit(CharacterArt.legsStand, x - 8, y - 2)
            canvas.blit(CharacterArt.heroCast, x - 8, y - 18)
            canvas.glowing { $0.blit(ItemArt.ember, x - 6, y - 34 + bob, remap: ItemArt.emberTints[b]) }
            lights.append(Light(pos: player.pos + Vec2(0, 2), radius: 100, color: Self.emberLight(b), strength: 1.6))
            return
        }
        if player.invulnerable > 0 && player.hurtFlash == 0 && (player.invulnerable / 4) & 1 == 1 { return }

        let remap = player.hurtFlash > 0 ? Remap.flash : nil
        let f = player.facing
        let step = player.moving ? Int(player.walk) & 3 : 0
        let side = f == .left || f == .right
        let bob = step & 1 == 1 ? 1 : 0
        let left = f == .left

        if player.swing > 0 && f == .up { drawSword(x, y - 8) }
        let legs: Sprite = side ? (step & 1 == 1 ? CharacterArt.legsSideStep : CharacterArt.legsSideStand)
            : (step & 1 == 1 ? CharacterArt.legsStep : CharacterArt.legsStand)
        canvas.blit(legs, x - 8, y - 2, flip: side ? left : step == 3, remap: remap)
        let torso = CharacterArt.hero.torso(f)
        canvas.blit(torso, x - 8, y - 18 + bob, flip: left, remap: remap)
        lighting.cast(torso, left: Float(x - 8), base: Float(y), flip: left, sky: sky, byPlayer: true)
        mirror(torso, x - 8, y + 1, flip: left, remap: remap, cx, cy)
        // The lantern swings from the belt.
        if player.swing == 0 {
            let swing = player.moving ? Int((sin(player.walk * .pi / 2) * 1.5).rounded()) : 0
            let lx = switch f { case .down: x - 10; case .up: x + 5; case .right: x - 1 + swing; case .left: x - 4 + swing }
            canvas.glowing { $0.blit(ItemArt.lantern, lx, y - 7 + bob, remap: remap) }
        }
        if player.swing > 0 && f != .up { drawSword(x, y - 8) }
    }

    private func drawRoll(_ x: Int, _ y: Int) {
        // A tucked cloak, spun in quarter turns.
        let phase = (player.roll / 4) & 3
        canvas.disc(x, y - 7, 7, Pal.ink)
        canvas.disc(x, y - 7, 6, Pal.index("U"))
        canvas.disc(x - 1, y - 8, 4, Pal.index("c"))
        let a = Float(phase) * .pi / 2 * (player.rollDir.x < 0 ? -1 : 1)
        let o = Vec2(angle: a, length: 4)
        canvas.disc(x + Int(o.x), y - 7 + Int(o.y), 1, Pal.index("O"))
        canvas.disc(x - Int(o.x), y - 7 - Int(o.y), 1, Pal.index("C"))
    }

    private func drawSword(_ x: Int, _ y: Int) {
        let a = swingAngle, origin = Vec2(Float(x), Float(y))
        // Crescent trail behind the blade, thinning with age.
        let p = swingProgress
        if p > 0.08 && p < 0.85 {
            let fade = 1 - smoothstep(0.5, 0.85, p)
            canvas.glow = Pal.glowBit
            for k in 0..<48 {
                let t = Float(k) / 48
                let ta = a - player.swingSide * t * min(2.1, p * 4)
                let thick = (1 - t) * 8 * fade
                var r: Float = Game.swordReach
                while r > Game.swordReach - thick {
                    let q = origin + Vec2(angle: ta, length: r)
                    canvas.set(Int(q.x), Int(q.y), Pal.index(t < 0.25 ? "W" : t < 0.6 ? "Y" : "C"))
                    r -= 0.8
                }
            }
            canvas.glow = 0
        }
        let dir = Vec2(angle: a), n = dir.perpendicular
        let blade = player.damage > 1 ? Pal.ramp("CiW") : Pal.ramp("NsW")
        for side in [-2, -1, 1, 2] as [Float] {
            canvas.line(origin + dir * 8 + n * (side * 0.9), origin + dir * 23 + n * (side * 0.5), Pal.ink)
        }
        canvas.line(origin + dir * 8 + n, origin + dir * 22 + n * 0.6, blade[0])
        canvas.line(origin + dir * 8 - n * 0.4, origin + dir * 24, blade[2])
        canvas.line(origin + dir * 9, origin + dir * 22, blade[1])
        canvas.line(origin + dir * 8 - n * 3, origin + dir * 8 + n * 3, Pal.index("O"))
        canvas.line(origin + dir * 4, origin + dir * 7, Pal.index("b"))
    }

    private func drawNPC(_ n: NPC, _ cx: Int, _ cy: Int, prompted: Bool) {
        let x = Int(n.pos.x) - cx, y = Int(n.pos.y) - cy
        let s = [CharacterArt.elder, CharacterArt.smith, CharacterArt.baker, CharacterArt.child][n.role.rawValue]
        let bob = (tick / 32 + n.role.rawValue) & 1
        canvas.foot = Int16(clamp(y, -2000, 2000))
        defer { canvas.foot = Canvas.flat }
        lighting.contact(x, y, 7, 2)
        lighting.cast(s, left: Float(x - 8), base: Float(y), sky: sky)
        occluders.append(Occluder(pos: n.pos, radius: 4))
        mirror(s, x - 8, y + 1, cx, cy)
        // Breathe by dropping everything but the feet by a pixel.
        canvas.blit(s, x - 8, y - s.height + 1)
        if bob == 1 {
            var top = Sprite(width: s.width, height: s.height - 5)
            for yy in 0..<top.height { for xx in 0..<s.width { top[xx, yy] = s[xx, yy] } }
            canvas.blit(top, x - 8, y - s.height + 2)
        }
        if n.talks == 0 && phase != .title && !prompted {
            let b = (tick / 16) & 1
            canvas.glowing { $0.text("!", x, y - 29 - b, Pal.ramp("YyO"), align: .center) }
        }
    }

    private func drawEnemy(_ e: Enemy, _ cx: Int, _ cy: Int) {
        let x = Int(e.pos.x.rounded()) - cx, y = Int(e.pos.y.rounded()) - cy, lift = Int(e.z.rounded())
        guard x > -40, x < Game.layerWidth + 40, y > -40, y < Game.layerHeight + 60 else { return }
        let spot = [6, 5, 6, 10, 14][e.kind.rawValue]
        canvas.foot = Int16(clamp(y, -2000, 2000))
        defer { canvas.foot = Canvas.flat }
        lighting.contact(x, y, spot, max(2, spot / 4))
        var sprite: Sprite, remap: Remap?
        var jitter = 0
        switch e.kind {
        case .slime:
            sprite = MonsterArt.slime[e.state == .acting ? 2 : e.timer < 8 || (e.age / 20) & 1 == 1 ? 1 : 0]
            remap = MonsterArt.slimeTints[e.biome]
        case .bat: sprite = MonsterArt.bat[e.state == .acting ? 0 : (e.age / 6) & 1]
        case .husk: sprite = MonsterArt.husk[e.state == .windup ? 1 : 0]
        case .golem:
            sprite = MonsterArt.golem
            if e.state == .windup { jitter = (e.age / 2) & 1 == 0 ? 1 : -1 }
        case .king:
            sprite = MonsterArt.king
            if e.state == .windup { jitter = (e.age / 2) & 1 == 0 ? 1 : -1 }
            lights.append(Light(pos: e.pos, radius: 92, color: Light.violet, strength: 1.3))
        }
        if e.frozen > 0 { remap = .frozen }
        if e.flash > 3 { remap = .flash }
        var rise: Float = 1
        if e.state == .spawning { rise = 1 - Float(e.timer) / 45; remap = Remap(solid: "v") }
        if e.kind == .king && bossIntro > 0 { rise = 1 - Float(bossIntro) / 150 }
        // Walkers bob as they move; flyers already do through z.
        let bob = e.kind == .husk || e.kind == .golem ? (e.age / 12) & 1 : 0
        canvas.blit(sprite, x - sprite.width / 2 + jitter, y - sprite.height + 1 - lift - bob, flip: e.faceLeft, remap: remap, rise: rise)
        if rise >= 1 {
            // Whatever flies throws its shadow from that much higher up.
            let left = Float(x - sprite.width / 2) + sky.shadow.x * Float(lift)
            lighting.cast(sprite, left: left, base: Float(y) + sky.shadow.y * Float(lift), flip: e.faceLeft, sky: sky)
            mirror(sprite, x - sprite.width / 2, y + 1 + lift, flip: e.faceLeft, remap: remap, cx, cy)
        }
        if e.kind != .king && lift < 8 { occluders.append(Occluder(pos: e.pos, radius: e.kind == .golem ? 8 : 4.5)) }
        if e.kind == .husk { lights.append(Light(pos: e.pos + Vec2(0, 2), radius: e.state == .windup ? 56 : 30, color: Light.violet, strength: 1, casts: false)) }
        if e.kind == .golem && e.state == .recovering {
            for k in 0..<3 {
                let a = Float(tick) * 0.1 + Float(k) * 2.1
                canvas.glowing { $0.disc(x + Int(cos(a) * 9), y - 22 + Int(sin(a) * 3), 1, Pal.index("y")) }
            }
        }
    }

    private func drawPickup(_ p: Pickup, _ cx: Int, _ cy: Int) {
        let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
        if p.age > 60 * 21 && (p.age / 5) & 1 == 0, case .ember = p.kind {} else if p.age > 60 * 21 && (p.age / 5) & 1 == 0 { return }
        canvas.foot = Int16(clamp(y, -2000, 2000))
        defer { canvas.foot = Canvas.flat }
        lighting.contact(x, y, 3, 1)
        switch p.kind {
        case .heart: canvas.blit(ItemArt.heartFull, x - 4, y - 9 - Int(p.z))
        case .coin: canvas.blit((p.age / 10) & 3 == 3 ? ItemArt.coinThin : ItemArt.coin, x - 3, y - 7 - Int(p.z))
        case .ember(let b):
            let bob = Int((sin(Float(tick) * 0.06) * 2).rounded())
            canvas.glowing { $0.blit(ItemArt.ember, x - 6, y - 14 - Int(p.z) + bob, remap: ItemArt.emberTints[b]) }
            lights.append(Light(pos: p.pos, radius: 96, color: Self.emberLight(b), strength: 1.6))
        }
    }

    private func drawProjectiles(_ cx: Int, _ cy: Int) {
        canvas.glow = Pal.glowBit
        defer { canvas.glow = 0 }
        for p in projectiles {
            // They fly at chest height.
            let under = p.pos + Vec2(0, 8)
            let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
            switch p.kind {
            case .ember:
                canvas.blit(ItemArt.bolt, x - 3, y - 3)
                lights.append(Light(pos: under, radius: 46, color: Light.fire, strength: 1.2))
            case .dark:
                canvas.blit(ItemArt.darkBolt, x - 4, y - 4)
                lights.append(Light(pos: under, radius: 36, color: Light.violet, strength: 1.2))
            case .flameWave:
                let a = p.vel.angle
                for k in -8...8 {
                    let t = Float(k) / 8
                    for (d, c) in [(Float(0), "Y"), (-2, "y"), (-4, "O"), (-6, "o")] as [(Float, Character)] {
                        let q = Vec2(angle: a + t * 0.95, length: 11 + d * (1 - abs(t)) * Float(min(p.life, 12)) / 12)
                        canvas.set(x + Int(q.x - cos(a) * 8), y + Int(q.y - sin(a) * 8), Pal.index(c))
                    }
                }
                lights.append(Light(pos: under, radius: 62, color: Light.fire, strength: 1.4))
            }
        }
    }

    private static let sparks = Set(Pal.ramp("oOyYvV"))

    private func drawParticles(_ cx: Int, _ cy: Int) {
        for p in particles {
            let c = p.ramp[min(p.ramp.count - 1, (p.maxLife - p.life) * p.ramp.count / max(1, p.maxLife))]
            let size = p.life < p.maxLife / 3 ? 1 : p.size
            canvas.glow = Self.sparks.contains(c) ? Pal.glowBit : 0
            canvas.rect(Int(p.pos.x) - cx, Int(p.pos.y - p.z) - cy, size, size, c)
        }
        canvas.glow = 0
    }

    /// Stateless ambience: every flake's position is a function of the tick.
    private func drawWeather(_ cx: Int, _ cy: Int) {
        let biome = phase == .title ? Biome.meadow : world.biome(Tile(camera))
        let night = ambient.g < 0.6
        let noise = Noise(seed: 4242)
        let t = Float(tick)
        func wrap(_ v: Float, _ n: Int) -> Int {
            let m = v.truncatingRemainder(dividingBy: Float(n))
            return Int(m < 0 ? m + Float(n) : m)
        }
        for i in 0..<(biome == .snow ? 110 : biome == .autumn ? 26 : night ? 16 : 0) {
            let a = noise.cell(i, 1), b = noise.cell(i, 2), s = noise.cell(i, 3)
            let w = Game.layerWidth + 20, h = Game.layerHeight + 20
            switch biome {
            case .snow:
                let x = wrap(a * Float(w) + sin(t * 0.02 + s * 9) * 8 - t * (0.25 + s * 0.3) - Float(cx), w) - 10
                let y = wrap(b * Float(h) + t * (0.5 + s * 0.7) - Float(cy), h) - 10
                canvas.rect(x, y, s > 0.75 ? 2 : 1, s > 0.75 ? 2 : 1, Pal.index(s > 0.4 ? "W" : "X"))
            case .autumn:
                let x = wrap(a * Float(w) + sin(t * 0.035 + s * 9) * 14 - t * 0.35 - Float(cx), w) - 10
                let y = wrap(b * Float(h) + t * (0.3 + s * 0.3) - Float(cy), h) - 10
                canvas.rect(x, y, (tick / 12 + i) & 1 == 0 ? 2 : 1, (tick / 12 + i) & 1 == 0 ? 1 : 2, Pal.index(["o", "O", "R", "y"][i & 3]))
            default:
                // Fireflies.
                let x = wrap(a * Float(w) + sin(t * 0.013 + s * 20) * 26 - Float(cx), w) - 10
                let y = wrap(b * Float(h) + cos(t * 0.017 + a * 20) * 18 - Float(cy), h) - 10
                let glow = sin(t * 0.05 + s * 30)
                if glow > -0.2 {
                    canvas.glowing { $0.set(x, y, Pal.index(biome == .fen ? "i" : "Y")) }
                    lights.append(Light(pos: Vec2(Float(x + cx), Float(y + cy)), radius: 15, color: biome == .fen ? Light.moss : RGB(1, 0.95, 0.5),
                                        strength: (glow + 0.2) * 0.8, casts: false))
                }
            }
        }
    }
}
