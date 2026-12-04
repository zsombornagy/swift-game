extension Game {
    static let swordReach: Float = 27
    static let returnSpeed: Float = 3.6
    /// Up to here, a swing is fresh enough to knock a bolt back.
    static let returnWindow: Float = 0.5

    func updatePlayer(_ input: Input) {
        player.holding = nil
        var move = input.move
        if move.length > 1 { move = move.normalized }
        if player.invulnerable > 0 { player.invulnerable -= 1 }
        if player.hurtFlash > 0 { player.hurtFlash -= 1 }
        if player.rollCooldown > 0 { player.rollCooldown -= 1 }
        if player.attackBuffer > 0 { player.attackBuffer -= 1 }
        if pressed.contains(.attack) { player.attackBuffer = 10 }

        if !pressed.isDisjoint(with: [.interact, .confirm]), interact() { return }
        updateCharge(held: input.held.contains(.attack), move)

        updateDrinking()
        if player.roll > 0 {
            player.roll -= 1
            let t = Float(player.roll) / Float(Player.rollFrames)
            world.slip(&player.pos, by: player.rollDir * ((1.1 + 2.3 * t) * (player.charm == .feather ? 1.35 : 1)), half: Player.half)
            if tick % 4 == 0 { dust(player.pos) }
            if player.embers.contains(.fen) { thornRoll() }
            cutGrass(at: player.pos)
        } else {
            if move.length > 0.15 {
                player.facing = Facing(move, current: player.facing)
                if player.swing == 0 { player.aim = move.normalized }
            }
            if player.drinking > 0 {
                // Both hands are busy.
            } else if pressed.contains(.roll) && player.rollCooldown == 0 {
                player.rollDir = move.length > 0.15 ? move.normalized : player.facing.vector
                player.roll = Player.rollFrames
                player.rollCooldown = Player.rollFrames + (player.charm == .feather ? 3 : 14)
                player.invulnerable = max(player.invulnerable, Player.rollFrames - 2)
                player.swing = 0
                player.spinning = false
                player.swingID += 1  // lets a thorned roll hit each foe once
                play(.roll)
            } else if player.attackBuffer > 0 && player.swing <= 3 {
                startSwing(move)
            }
            // Holding the sword back slows down little by little, so that nobody stumbles who only presses a bit long.
            let speed: Float = player.swing > 4 || player.drinking > 0 ? 0.55 : lerp(1.35, 0.85, min(1, Float(player.charge) / 14))
            player.moving = move.length > 0.15
            if player.moving {
                if let way = push(move) { world.move(&player.pos, by: way, half: Player.half) } else { world.slip(&player.pos, by: move * speed, half: Player.half) }
                let before = Int(player.walk)
                player.walk += speed * 0.1
                if Int(player.walk) != before, Int(player.walk) & 1 == 0 { play(footstep) }
            } else {
                player.walk = 0
                player.pushing = 0
            }
        }

        if player.knock.length > 0.1 {
            world.move(&player.pos, by: player.knock, half: Player.half)
            player.knock *= 0.82
        }
        // Villagers are solid, gently.
        for n in npcs {
            let d = player.pos - n.pos
            if d.length < 10 && d.length > 0.01 { world.move(&player.pos, by: d.normalized * (10 - d.length), half: Player.half) }
        }
        if bossActive {
            let c = world.village.center, d = player.pos - c, limit: Float = 8.5 * 16
            if d.length > limit { world.move(&player.pos, by: d.normalized * (limit - d.length), half: Player.half) }
        }
        if player.swing > 0 { updateSwing() }
    }

    /// Half hearts in one flask.
    static let potionStrength = 6

    private func updateDrinking() {
        if player.drinking > 0 {
            player.drinking -= 1
            guard player.drinking == 0 else { return }
            player.potions -= 1
            stats.potions += 1
            player.hp = min(player.maxHP, player.hp + Self.potionStrength)
            play(.heal)
            burst(player.body, "PRW", count: 14, speed: 1.4)
        } else if pressed.contains(.drink), player.potions > 0, player.hp < player.maxHP, player.roll == 0, player.swing == 0 {
            player.drinking = Player.drinkFrames
            player.attackBuffer = 0
            play(.drink)
        }
    }

    /// Held for a while after a swing, the sword gathers light. Let go, it strikes everyone around.
    private func updateCharge(held: Bool, _ move: Vec2) {
        // A roll does not lose what was gathered. It only waits.
        guard player.roll == 0, player.drinking == 0, player.swing == 0 else { return }
        if held {
            guard !player.charged else { return }
            player.charge += 1
            if player.charged {
                play(.charged)
                burst(player.body + Vec2(angle: restAngle, length: 20), "WYy", count: 8, speed: 1.2)
            }
        } else if player.charged {
            startSwing(move, spinning: true)
        } else {
            player.charge = 0
        }
    }

    /// Where the blade is held back, which is where the last swing ended and the next begins.
    var restAngle: Float { player.aim.angle + player.swingSide * 1.25 }

    private func startSwing(_ move: Vec2, spinning: Bool = false) {
        player.attackBuffer = 0
        player.charge = 0
        player.spinning = spinning
        player.swing = player.swingLength
        player.swingID += 1
        player.swingSide = -player.swingSide
        if move.length > 0.15 { player.aim = move.normalized }
        player.facing = Facing(player.aim, current: player.facing)
        play(spinning ? .spin : .swing)
        if player.embers.contains(.autumn) {
            let waves = spinning ? 8 : 1
            for k in 0..<waves {
                let way = k == 0 ? player.aim : Vec2(angle: player.aim.angle + Float(k) / Float(waves) * 2 * .pi)
                projectiles.append(Projectile(kind: .flameWave, pos: player.body + way * 18, vel: way * 3.1, life: 24, swing: player.swingID))
            }
        }
    }

    /// 0 at the start of the swing, 1 at the end.
    var swingProgress: Float { 1 - Float(player.swing) / Float(player.swingLength) }
    var swingAngle: Float { player.swingAngle(at: swingProgress) }

    private func updateSwing() {
        player.swing -= 1
        defer { if player.swing == 0 { player.spinning = false } }
        let p = swingProgress
        guard p > 0.1 && p < 0.75 else { return }
        for i in enemies.indices where enemies[i].lastSwing != player.swingID && enemies[i].state != .spawning {
            let d = enemies[i].body - player.body
            let reach = player.reach + enemies[i].radius
            guard d.length < reach, d.length < 12 || inArc(d) else { continue }
            hurt(enemy: i, damage: player.blow, from: player.body, swing: player.swingID)
        }
        for k in [Float(10), 20, 28] { cutGrass(at: player.pos + Vec2(angle: swingAngle, length: k)) }
        quench { p in
            let d = p - player.pos
            return d.length < player.reach + 6 && (d.length < 12 || inArc(d))
        }
        // Swatting a projectile out of the air always feels good. Waiting for it and then swinging sends it back.
        for i in projectiles.indices where !projectiles[i].friendly {
            let d = projectiles[i].pos - player.body
            if d.length < player.reach, inArc(d) {
                if player.spinning || p < Self.returnWindow { sendBack(i) } else {
                    projectiles[i].life = 0
                    burst(projectiles[i].pos, "WYO", count: 6, speed: 1.4)
                    play(.clink)
                }
            }
        }
    }

    private func inArc(_ d: Vec2) -> Bool { player.spinning || abs(angleDelta(d.angle, player.aim.angle)) < 1.35 }

    private func sendBack(_ i: Int) {
        let p = projectiles[i], thrower = enemies.first { $0.id == p.from }
        let way = thrower.map { $0.body - p.pos } ?? p.vel * -1
        projectiles[i] = Projectile(kind: .returned, pos: p.pos, vel: way.normalized * Self.returnSpeed, life: 90, damage: player.damage * 2 + 1, from: p.from)
        burst(p.pos, "WiC", count: 10, speed: 1.9)
        play(.returned)
    }

    private func thornRoll() {
        for i in enemies.indices where enemies[i].lastSwing != player.swingID && enemies[i].state != .spawning {
            if enemies[i].body.distance(to: player.body) < enemies[i].radius + 12 {
                hurt(enemy: i, damage: 1, from: player.body, swing: player.swingID)
            }
        }
        if tick % 2 == 0 { burst(player.body, "lhG", count: 1, speed: 0.8) }
    }

    private var footstep: Sound {
        switch world.ground[Tile(player.pos)] {
        case .snow: .stepSnow
        case .fen: .stepWet
        case .plank: .stepWood
        case .stone: .stepStone
        default: .stepSoft
        }
    }

    func cutGrass(at p: Vec2) {
        guard let id = world.prop(Tile(p)), world.props[id].active, world.props[id].kind == .tallGrass else { return }
        world.props[id].active = false
        stats.grassCut += 1
        play(.cut)
        let c = world.props[id].tile.center
        let ramp: String = switch world.props[id].biome {
        case .meadow: "lHh"
        case .autumn: "yAa"
        case .fen: "QqM"
        case .snow: "WXx"
        }
        burst(c, ramp, count: 7, speed: 1.2)
        if rng.chance(0.1) { drop(.coin, at: c) } else if rng.chance(player.hp < player.maxHP ? 0.05 : 0.02) { drop(.heart, at: c) }
    }

    func hurtPlayer(_ damage: Int, from: Vec2) {
        guard !invincible, player.invulnerable == 0, phase == .playing, player.hp > 0 else { return }
        let damage = damage + (!player.embers.isEmpty && (activeShrine != nil || bossActive) ? difficulty.harm : 0)
        player.hp -= damage
        stats.damageTaken += damage
        player.invulnerable = 50
        player.hurtFlash = 8
        player.knock = (player.body - from).normalized * 3.6
        player.swing = 0
        player.spinning = false
        player.charge = 0
        player.drinking = 0
        stopForHit(5)
        play(.hurt)
        burst(player.body, "WPR", count: 8, speed: 1.6)
    }

    // MARK: - Talking and opening

    enum Target { case npc(Int), prop(Int) }

    /// Whatever pressing "interact" would use right now.
    var interactTarget: Target? {
        guard !bossActive, activeShrine == nil, activeSite == nil else { return nil }
        let nearest = npcs.indices.min { npcs[$0].pos.distance(to: player.pos) < npcs[$1].pos.distance(to: player.pos) }
        if let i = nearest, npcs[i].pos.distance(to: player.pos) < 20 { return .npc(i) }
        let t = Tile(player.pos)
        var best: (Int, Float)?
        for dy in -2...2 {
            for dx in -2...2 {
                guard let id = world.prop(Tile(t.x + dx, t.y + dy)) else { continue }
                let p = world.props[id], d = p.tile.center.distance(to: player.pos)
                let usable: Bool = switch p.kind {
                case .chest: p.active && d < 23
                case .sign: d < 22
                case .greatLantern: d < 26
                default: false
                }
                if usable && d < (best?.1 ?? .infinity) { best = (id, d) }
            }
        }
        return best.map { .prop($0.0) }
    }

    private func interact() -> Bool {
        switch interactTarget {
        case .npc(let i):
            talk(to: i)
            return true
        case .prop(let id):
            switch world.props[id].kind {
            case .chest:
                if let k = world.charms.firstIndex(where: { $0.chest == id }) { openCharm(k) } else { openChest(id) }
            case .sign: say("Signpost", [world.signText[id] ?? "The paint has worn away."])
            default: touchLantern()
            }
            return true
        case nil:
            return false
        }
    }

    private func openChest(_ id: Int) {
        world.props[id].active = false
        stats.chests += 1
        play(.chest)
        let p = world.props[id].tile.center
        burst(p, "WYy", count: 14, speed: 1.5)
        let coins = 5 + rng.int(0..<4)
        // They leap out toward whoever opened it, fanned out, and come over one by one.
        let toward = (player.pos - p).angle
        for k in 0...coins {
            let spread = (Float(k) / Float(coins) - 0.5) * 2.4
            let dir = Vec2(angle: toward + spread), from = p + dir * 13
            // The chest is solid, and anything that starts inside it stays there.
            let start = world.blocked(from, half: Vec2(2, 2), flying: false) ? player.pos : from
            pickups.append(Pickup(kind: k == coins / 2 ? .heart : .coin, pos: start, vel: dir * rng.range(0.5, 1.1), z: 9, vz: rng.range(1.5, 2.1), wait: 50 + k * 5))
        }
        showBanner("\(coins) glimmers", "and a heart")
    }
}
