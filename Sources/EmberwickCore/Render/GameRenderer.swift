/// Draws the current state of a `Game`. Nothing here feeds back into the
/// simulation, so tests can skip rendering entirely.
extension Game {
    private enum Drawable { case prop(Int), enemy(Int), npc(Int), pickup(Int), player }

    public func render() {
        ui.clear()
        lighting.begin()
        worldDim = 0
        let cx = Int(camera.x.rounded(.down)) - Game.width / 2 - Game.margin
        let cy = Int(camera.y.rounded(.down)) - Game.height / 2 - Game.margin
        layerOrigin = (cx, cy)
        playerPixel = (Int(player.pos.x.rounded()), Int(player.pos.y.rounded()))

        canvas.clear(Pal.index("0"))
        playerCanvas.clear()
        frontCanvas.clear()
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

        var sky = ambient
        if worldDim > 0 {
            lighting.begin()
            sky = RGB.mix(ambient, RGB(0.10, 0.08, 0.16), worldDim)
        }
        let table = lighting.table(ambient: sky, tick: tick, hurt: player.hurtFlash > 4)
        lighting.resolve(canvas, table: table, into: &layers.back)
        lighting.resolve(playerCanvas, table: table, into: &layers.player)
        lighting.resolve(frontCanvas, table: table, into: &layers.front)
        let base = Pal.cycled(tick: tick)
        for i in ui.pixels.indices {
            let c = Int(ui.pixels[i])
            layers.ui[i] = c == 0 ? 0 : 0xFF00_0000 | base[c]
        }
    }

    // MARK: - World

    private func drawScene(_ cx: Int, _ cy: Int) {
        var list: [(y: Float, what: Drawable)] = []
        let x0 = cx / tileSize - 5, x1 = (cx + Game.layerWidth) / tileSize + 2
        let y0 = cy / tileSize - 2, y1 = (cy + Game.layerHeight) / tileSize + 4
        for y in y0...y1 {
            for x in x0...x1 {
                guard let id = world.prop(Tile(x, y)) else { continue }
                let p = world.props[id]
                guard p.tile == Tile(x, y) else { continue }
                if p.kind == .flower {
                    let s = p.biome == .autumn || p.biome == .fen ? Scenery.mushrooms : Scenery.flowers[p.variant % 4]
                    if p.biome != .snow || p.variant == 0 { canvas.blit(s, x * 16 - cx, y * 16 + 3 - cy) }
                    continue
                }
                let base = p.kind == .house ? Float(y + 2) * 16 : Float(y + 1) * 16 - 2
                list.append((base, .prop(id)))
            }
        }
        for i in enemies.indices {
            // The king floats above the rooftops; hiding behind one is unfair.
            list.append((enemies[i].pos.y + (enemies[i].kind == .king ? 64 : 0), .enemy(i)))
        }
        if !bossActive { for i in npcs.indices { list.append((npcs[i].pos.y, .npc(i))) } }
        for i in pickups.indices { list.append((pickups[i].pos.y, .pickup(i))) }
        if phase != .title && phase != .dead { list.append((player.pos.y, .player)) }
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
        if phase != .title && phase != .dead {
            let breath = sin(Float(tick) * 0.03) * 1.5
            lighting.add(x: Int(player.pos.x.rounded()) - cx, y: Int(player.pos.y.rounded()) - 8 - cy,
                         radius: player.lightRadius + breath, strength: 1.5)
        }
    }

    private func drawProp(_ id: Int, _ cx: Int, _ cy: Int) {
        let p = world.props[id]
        let x = p.tile.x * 16 + 8 - cx, y = p.tile.y * 16 + 16 - cy
        func stand(_ s: Sprite, dy: Int = 0, shadow: Int = 0, translucent: Bool = false) {
            if shadow > 0 { canvas.shadow(x + 1, y - 2 + dy, shadow, max(2, shadow / 3)) }
            canvas.blit(s, x - s.width / 2, y - s.height + dy, translucent: translucent)
        }
        switch p.kind {
        case .tree:
            let s = Scenery.trees[p.biome]![p.variant]
            let dx = player.pos.x - (p.tile.center.x), dy = Float(p.tile.y * 16 + 14) - player.pos.y
            let hiding = phase != .title && phase != .dead && abs(dx) < 17 && dy > 2 && dy < 42
            stand(s, shadow: 12, translucent: hiding)
        case .rock: stand(Scenery.rocks[p.biome]![p.variant], shadow: 8)
        case .bush: stand(Scenery.bushes[p.biome]![p.variant], shadow: 8)
        case .stump: stand(Scenery.stump, shadow: 7)
        case .tallGrass:
            guard p.active else { return }
            let s = Scenery.tallGrass[p.biome]![p.variant]
            // The phase varies across the field, so gusts travel through it.
            let gust = sin(Float(tick) * 0.035 - Float(p.tile.x) * 0.5 - Float(p.tile.y) * 0.25)
            canvas.blit(s, x - s.width / 2, y - s.height, bend: gust * 2)
        case .wall: stand(Scenery.walls[p.variant])
        case .gate: if p.active { stand(Scenery.gate, dy: -1) }
        case .torch:
            stand(Scenery.torch)
            let lit = world.shrines.indices.contains { i in
                let s = world.shrines[i]
                return s.center.distance(to: p.tile) < 8 && (s.cleared || activeShrine == i)
            }
            if lit { flame(x, y - 8, 0, seed: id); lighting.add(x: x, y: y - 8, radius: 48, strength: 0.9) }
        case .house:
            let s = Scenery.houses[p.variant]
            canvas.shadow(x + 26, y + 15, 36, 4)
            canvas.blit(s, x + 24 - s.width / 2, y + 16 - s.height)
            for wx in [8, 48] { lighting.add(x: x + 24 - 36 + wx + 7, y: y + 16 - 21, radius: 34, strength: 0.75) }
        case .greatLantern:
            let s = Scenery.greatLantern
            canvas.shadow(x + 2, y, 20, 5)
            canvas.blit(s, x - 17, y - s.height + 2)
            if lanternLit {
                flame(x, y - 42, 3, seed: 1)
                lighting.add(x: x, y: y - 46, radius: 190, strength: 1.4)
            } else {
                let n = phase == .title ? 3 : player.embers.count
                if n > 0 { flame(x, y - 42, 1, seed: 1); lighting.add(x: x, y: y - 44, radius: 30 + Float(n) * 14, strength: 0.8) }
            }
        case .pedestal:
            stand(Scenery.pedestal, shadow: 11)
            if let s = world.shrines.first(where: { $0.center == p.tile }), !s.cleared {
                let bob = Int((sin(Float(tick) * 0.05) * 2).rounded())
                canvas.blit(ItemArt.ember, x - 6, y - 27 + bob, remap: ItemArt.emberTints[p.biome])
                lighting.add(x: x, y: y - 20, radius: 44, strength: 1)
            }
        case .sign: stand(Scenery.sign, shadow: 6)
        case .chest:
            stand(p.active ? Scenery.chest : Scenery.chestOpen, dy: -2, shadow: 8)
            if p.active && (tick / 8 + id) % 14 == 0 { canvas.disc(x + 3, y - 11, 1, Pal.white) }
        case .flower: break
        }
    }

    /// Little procedural fire: stacked discs that shrink and wobble upward.
    private func flame(_ x: Int, _ y: Int, _ size: Int, seed: Int) {
        for (k, c) in Pal.ramp("oOyY").enumerated() {
            let r = size + 2 - k + (k == 0 ? 1 : 0)
            guard r > 0 else { continue }
            let w = sin(Float(tick) * 0.24 + Float(k + seed)) * Float(k) * 0.5
            canvas.disc(x + Int(w.rounded()), y - k * 2 - size + (tick / 5 + seed + k) % 2, r, c)
        }
        canvas.set(x + (tick / 4 + seed) % 5 - 2, y - 9 - size * 2 - tick / 2 % 5, Pal.index("y"))
    }

    private func drawPlayer(_ cx: Int, _ cy: Int) {
        let x = Int(player.pos.x.rounded()) - cx, y = Int(player.pos.y.rounded()) - cy
        canvas.shadow(x, y, 7, 2)
        if player.roll > 0 { return drawRoll(x, y) }
        if let b = player.holding {
            let bob = Int((sin(Float(tick) * 0.07) * 1.5).rounded())
            canvas.blit(CharacterArt.legsStand, x - 8, y - 2)
            canvas.blit(CharacterArt.heroCast, x - 8, y - 18)
            canvas.blit(ItemArt.ember, x - 6, y - 34 + bob, remap: ItemArt.emberTints[b])
            lighting.add(x: x, y: y - 28, radius: 80, strength: 1)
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
        canvas.blit(CharacterArt.hero.torso(f), x - 8, y - 18 + bob, flip: left, remap: remap)
        // The lantern swings from the belt.
        if player.swing == 0 {
            let swing = player.moving ? Int((sin(player.walk * .pi / 2) * 1.5).rounded()) : 0
            let lx = switch f { case .down: x - 10; case .up: x + 5; case .right: x - 1 + swing; case .left: x - 4 + swing }
            canvas.blit(ItemArt.lantern, lx, y - 7 + bob, remap: remap)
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
        canvas.shadow(x, y, 7, 2)
        // Breathe by dropping everything but the feet by a pixel.
        canvas.blit(s, x - 8, y - s.height + 1)
        if bob == 1 {
            var top = Sprite(width: s.width, height: s.height - 5)
            for yy in 0..<top.height { for xx in 0..<s.width { top[xx, yy] = s[xx, yy] } }
            canvas.blit(top, x - 8, y - s.height + 2)
        }
        if n.talks == 0 && phase != .title && !prompted {
            let b = (tick / 16) & 1
            canvas.text("!", x, y - 29 - b, Pal.ramp("YyO"), align: .center)
        }
        lighting.add(x: x, y: y - 8, radius: 22, strength: 0.4)
    }

    private func drawEnemy(_ e: Enemy, _ cx: Int, _ cy: Int) {
        let x = Int(e.pos.x.rounded()) - cx, y = Int(e.pos.y.rounded()) - cy, lift = Int(e.z.rounded())
        guard x > -40, x < Game.layerWidth + 40, y > -40, y < Game.layerHeight + 60 else { return }
        let shadow = [6, 5, 6, 10, 14][e.kind.rawValue]
        canvas.shadow(x, y, shadow, max(2, shadow / 4))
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
            lighting.add(x: x, y: y - 20, radius: 62, strength: 0.8)
        }
        if e.frozen > 0 { remap = .frozen }
        if e.flash > 3 { remap = .flash }
        var rise: Float = 1
        if e.state == .spawning { rise = 1 - Float(e.timer) / 45; remap = Remap(solid: "v") }
        if e.kind == .king && bossIntro > 0 { rise = 1 - Float(bossIntro) / 150 }
        // Walkers bob as they move; flyers already do through z.
        let bob = e.kind == .husk || e.kind == .golem ? (e.age / 12) & 1 : 0
        canvas.blit(sprite, x - sprite.width / 2 + jitter, y - sprite.height + 1 - lift - bob, flip: e.faceLeft, remap: remap, rise: rise)
        if e.kind == .husk { lighting.add(x: x, y: y - 11, radius: e.state == .windup ? 34 : 16, strength: 0.7) }
        if e.kind == .golem && e.state == .recovering {
            for k in 0..<3 {
                let a = Float(tick) * 0.1 + Float(k) * 2.1
                canvas.disc(x + Int(cos(a) * 9), y - 22 + Int(sin(a) * 3), 1, Pal.index("y"))
            }
        }
    }

    private func drawPickup(_ p: Pickup, _ cx: Int, _ cy: Int) {
        let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
        if p.age > 60 * 21 && (p.age / 5) & 1 == 0, case .ember = p.kind {} else if p.age > 60 * 21 && (p.age / 5) & 1 == 0 { return }
        canvas.shadow(x, y, 3, 1)
        switch p.kind {
        case .heart: canvas.blit(ItemArt.heartFull, x - 4, y - 9 - Int(p.z))
        case .coin: canvas.blit((p.age / 10) & 3 == 3 ? ItemArt.coinThin : ItemArt.coin, x - 3, y - 7 - Int(p.z))
        case .ember(let b):
            let bob = Int((sin(Float(tick) * 0.06) * 2).rounded())
            canvas.blit(ItemArt.ember, x - 6, y - 14 - Int(p.z) + bob, remap: ItemArt.emberTints[b])
            lighting.add(x: x, y: y - 12, radius: 70, strength: 1.2)
        }
    }

    private func drawProjectiles(_ cx: Int, _ cy: Int) {
        for p in projectiles {
            let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
            switch p.kind {
            case .ember:
                canvas.blit(ItemArt.bolt, x - 3, y - 3)
                lighting.add(x: x, y: y, radius: 30, strength: 0.9)
            case .dark:
                canvas.blit(ItemArt.darkBolt, x - 4, y - 4)
                lighting.add(x: x, y: y, radius: 20, strength: 0.7)
            case .flameWave:
                let a = p.vel.angle
                for k in -8...8 {
                    let t = Float(k) / 8
                    for (d, c) in [(Float(0), "Y"), (-2, "y"), (-4, "O"), (-6, "o")] as [(Float, Character)] {
                        let q = Vec2(angle: a + t * 0.95, length: 11 + d * (1 - abs(t)) * Float(min(p.life, 12)) / 12)
                        canvas.set(x + Int(q.x - cos(a) * 8), y + Int(q.y - sin(a) * 8), Pal.index(c))
                    }
                }
                lighting.add(x: x, y: y, radius: 40, strength: 1)
            }
        }
    }

    private func drawParticles(_ cx: Int, _ cy: Int) {
        for p in particles {
            let c = p.ramp[min(p.ramp.count - 1, (p.maxLife - p.life) * p.ramp.count / max(1, p.maxLife))]
            let size = p.life < p.maxLife / 3 ? 1 : p.size
            canvas.rect(Int(p.pos.x) - cx, Int(p.pos.y - p.z) - cy, size, size, c)
        }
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
                    canvas.set(x, y, Pal.index(biome == .fen ? "i" : "Y"))
                    lighting.add(x: x, y: y, radius: 9, strength: (glow + 0.2) * 0.8)
                }
            }
        }
    }
}
