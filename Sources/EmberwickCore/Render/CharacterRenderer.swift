/// The player, villagers and monsters.
extension PixelRenderer {
    func drawPlayer(_ cx: Int, _ cy: Int) {
        let x = Int(player.pos.x.rounded()) - cx, y = Int(player.pos.y.rounded()) - cy
        canvas.stand(at: y)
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

        if player.drinking > 0 { return drawDrinking(x, y, cx, cy) }
        let remap = player.hurtFlash > 0 ? Remap.flash : nil
        let f = player.facing
        let step = player.moving ? Int(player.walk) & 3 : 0
        let side = f == .left || f == .right
        let bob = step & 1 == 1 ? 1 : 0
        let left = f == .left

        let armed = player.swing > 0 || player.charge > 0
        if armed && f == .up { drawSword(x, y - 8) }
        let legs: Sprite = side ? (step & 1 == 1 ? CharacterArt.legsSideStep : CharacterArt.legsSideStand)
            : (step & 1 == 1 ? CharacterArt.legsStep : CharacterArt.legsStand)
        canvas.blit(legs, x - 8, y - 2, flip: side ? left : step == 3, remap: remap)
        let torso = CharacterArt.hero.torso(f)
        canvas.blit(torso, x - 8, y - 18 + bob, flip: left, remap: remap)
        lighting.cast(torso, left: Float(x - 8), base: Float(y), flip: left, sky: sky, byPlayer: true)
        mirror(torso, x - 8, y + 1, flip: left, remap: remap, cx, cy)
        // The lantern swings from the belt.
        if !armed {
            let swing = player.moving ? Int((sin(player.walk * .pi / 2) * 1.5).rounded()) : 0
            let lx = switch f { case .down: x - 10; case .up: x + 5; case .right: x - 1 + swing; case .left: x - 4 + swing }
            canvas.glowing { $0.blit(ItemArt.lantern, lx, y - 7 + bob, remap: remap) }
        }
        if armed && f != .up { drawSword(x, y - 8) }
    }

    /// Head back, flask up, until it is empty.
    private func drawDrinking(_ x: Int, _ y: Int, _ cx: Int, _ cy: Int) {
        let step = player.moving ? Int(player.walk) & 3 : 0, torso = CharacterArt.heroCast
        canvas.blit(step & 1 == 1 ? CharacterArt.legsStep : CharacterArt.legsStand, x - 8, y - 2, flip: step == 3)
        canvas.blit(torso, x - 8, y - 18)
        lighting.cast(torso, left: Float(x - 8), base: Float(y), sky: sky, byPlayer: true)
        mirror(torso, x - 8, y + 1, cx, cy)
        var flask = ItemArt.potion
        let left = Float(player.drinking) / Float(Player.drinkFrames), full = 6, bottom = 10
        for yy in full..<max(full, bottom + 1 - Int((left * Float(bottom + 1 - full)).rounded(.up))) {
            for xx in 0..<flask.width where flask[xx, yy] != Pal.ink && flask[xx, yy] != 0 { flask[xx, yy] = Pal.index(xx < 4 ? "X" : "x") }
        }
        canvas.blit(flask, x - 4, y - 30)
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
        let out = player.swing > 0, a = out ? swingAngle : restAngle, origin = Vec2(Float(x), Float(y)), reach = player.reach
        // Crescent trail behind the blade, thinning with age.
        let p = swingProgress
        if out && p > 0.08 && p < 0.85 {
            let fade = 1 - smoothstep(player.spinning ? 0.65 : 0.5, 0.85, p), steps = player.spinning ? 150 : 48
            let span = player.spinning ? min(5.2, p * 9) : min(2.1, p * 4)
            canvas.glow = Pal.glowBit
            for k in 0..<steps {
                let t = Float(k) / Float(steps)
                let ta = a - player.swingSide * t * span
                let thick = (1 - t) * (player.spinning ? 11 : 8) * fade
                var r = reach
                while r > reach - thick {
                    let q = origin + Vec2(angle: ta, length: r)
                    canvas.set(Int(q.x), Int(q.y), Pal.index(t < 0.25 ? "W" : t < 0.6 ? "Y" : "C"))
                    r -= 0.8
                }
            }
            canvas.glow = 0
        }
        let dir = Vec2(angle: a), n = dir.perpendicular
        let blade = player.damage > 1 ? Pal.ramp("CiW") : Pal.ramp("NsW")
        // A spin reaches further.
        let tip = reach - 3
        for side in [-2, -1, 1, 2] as [Float] {
            canvas.line(origin + dir * 8 + n * (side * 0.9), origin + dir * (tip - 1) + n * (side * 0.5), Pal.ink)
        }
        canvas.line(origin + dir * 8 + n, origin + dir * (tip - 2) + n * 0.6, blade[0])
        canvas.line(origin + dir * 8 - n * 0.4, origin + dir * tip, blade[2])
        canvas.line(origin + dir * 9, origin + dir * (tip - 2), blade[1])
        // Light climbs from the hilt to the tip while it is held back.
        let gathered = player.spinning ? 1 : min(1, Float(player.charge) / Float(Player.chargeFrames))
        if gathered > 0 {
            let end = 8 + (tip - 8) * gathered
            canvas.glowing { c in
                c.line(origin + dir * 8 + n, origin + dir * end + n * 0.6, Pal.index("y"))
                c.line(origin + dir * 8 - n * 0.4, origin + dir * end, Pal.index("Y"))
                c.line(origin + dir * 9, origin + dir * end, Pal.white)
            }
            lights.append(Light(pos: player.pos + dir * end, radius: 20 + 26 * gathered, color: Light.lantern, strength: 1.1 * gathered, casts: false))
        }
        canvas.line(origin + dir * 8 - n * 3, origin + dir * 8 + n * 3, Pal.index("O"))
        canvas.line(origin + dir * 4, origin + dir * 7, Pal.index("b"))
    }

    func drawNPC(_ n: NPC, _ cx: Int, _ cy: Int) {
        let x = Int(n.pos.x) - cx, y = Int(n.pos.y) - cy
        let s = CharacterArt.villager(n.role, land: n.land, look: gaze(n), eyesShut: (tick + n.role.rawValue * 71) % 230 < 7)
        canvas.stand(at: y)
        defer { canvas.foot = Canvas.flat }
        lighting.contact(x, y, 7, 2)
        lighting.cast(s, left: Float(x - 8), base: Float(y), sky: sky)
        occluders.append(Occluder(pos: n.pos, radius: 4))
        mirror(s, x - 8, y + 1, cx, cy)
        canvas.blit(s, x - 8, y - s.height + 1)
    }

    func drawEnemy(_ e: Enemy, _ cx: Int, _ cy: Int) {
        let x = Int(e.pos.x.rounded()) - cx, y = Int(e.pos.y.rounded()) - cy, lift = Int(e.z.rounded())
        guard x > -40, x < canvas.width + 40, y > -40, y < canvas.height + 60 else { return }
        let spot = switch e.kind {
        case .bat: 5
        case .slime: e.big ? 9 : 6
        case .husk: 6
        case .golem: 10
        case .king: 14
        }
        canvas.stand(at: y)
        defer { canvas.foot = Canvas.flat }
        lighting.contact(x, y, spot, max(2, spot / 4))
        var sprite: Sprite, remap: Remap?
        var jitter = 0
        switch e.kind {
        case .slime:
            sprite = (e.big ? MonsterArt.bigSlime : MonsterArt.slime)[e.state == .acting ? 2 : e.timer < 8 || (e.age / 20) & 1 == 1 ? 1 : 0]
            remap = MonsterArt.slimeTints[e.biome]
        case .bat: sprite = MonsterArt.bat[e.state == .acting ? 0 : (e.age / 6) & 1]
        case .husk: sprite = MonsterArt.husk[e.state == .windup ? 1 : 0]
        case .golem:
            sprite = e.state == .windup && e.move == 1 ? MonsterArt.golemRaised : MonsterArt.golem
            if e.state == .windup { jitter = (e.age / 2) & 1 == 0 ? 1 : -1 }
        case .king:
            sprite = MonsterArt.king(e.power, after: e.powerBefore, age: e.powerAge)
            if e.state == .windup { jitter = (e.age / 2) & 1 == 0 ? 1 : -1 }
            lights.append(Light(pos: e.pos, radius: 92, color: Light.king(e.power, after: e.powerBefore, age: Float(e.powerAge)), strength: 1.3))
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
        if e.kind != .king && lift < 8 { occluders.append(Occluder(pos: e.pos, radius: e.kind == .golem ? 8 : e.big ? 6.5 : 4.5)) }
        if e.kind == .husk { lights.append(Light(pos: e.pos + Vec2(0, 2), radius: e.state == .windup ? 56 : 30, color: Light.violet, strength: 1, casts: false)) }
        if e.kind == .golem && e.state == .recovering {
            for k in 0..<3 {
                let a = Float(tick) * 0.1 + Float(k) * 2.1
                canvas.glowing { $0.disc(x + Int(cos(a) * 9), y - 22 + Int(sin(a) * 3), 1, Pal.index("y")) }
            }
        }
    }
}
