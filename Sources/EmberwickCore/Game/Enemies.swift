extension Game {
    @discardableResult
    func spawn(_ kind: EnemyKind, biome: Biome, at p: Vec2) -> Int {
        var e = Enemy(id: nextEnemyID, kind: kind, biome: biome, pos: p, hp: kind == .king ? difficulty.kingHP : nil)
        nextEnemyID += 1
        e.cooldown = 40 + rng.int(0..<60)
        if kind == .slime, biome == .fen, !bossActive, rng.chance(0.4) { e.grow() }
        enemies.append(e)
        return enemies.count - 1
    }

    /// Wandering monsters exist only near the player, and come back later.
    func updateSpawns() {
        guard tick % 12 == 0 else { return }
        if activeShrine == nil && activeSite == nil && !bossActive {
            for i in world.spawns.indices where !world.spawns[i].alive && world.spawns[i].readyAt <= tick {
                let s = world.spawns[i], to = s.tile.center - player.pos
                // Out of sight even in the largest view, whatever the window is.
                let hidden = abs(to.x) > Float(Game.maxWidth / 2 + 30) || abs(to.y) > Float(Game.maxHeight / 2 + 30)
                if hidden && to.length < 390 {
                    let e = spawn(s.kind, biome: s.biome, at: s.tile.center)
                    enemies[e].spawn = i
                    world.spawns[i].alive = true
                }
            }
        }
        enemies.removeAll { e in
            // Half a slime has no place to come back to.
            guard !e.summoned, e.kind != .king, e.pos.distance(to: player.pos) > 420 else { return false }
            if let s = e.spawn { world.spawns[s].alive = false }
            return true
        }
    }

    /// Clears the field. Wandering monsters may come back later.
    func dismissEnemies() {
        for e in enemies { if let s = e.spawn { world.spawns[s].alive = false } }
        enemies.removeAll()
    }

    func updateEnemies() {
        for i in enemies.indices {
            var e = enemies[i]
            e.age += 1
            if e.flash > 0 { e.flash -= 1 }
            if e.frozen > 0 {
                e.frozen -= 1
            } else {
                think(&e)
            }
            if e.knock.length > 0.1 {
                world.move(&e.pos, by: e.knock, half: e.kind.half, flying: e.kind.flies)
                e.knock *= 0.8
            }
            enemies[i] = e
            if e.state != .spawning, e.frozen == 0, e.body.distance(to: player.body) < e.radius + 5 {
                hurtPlayer(e.kind.contactDamage, from: e.body)
            }
        }
        separate()
        reapDead()
    }

    /// Pushes overlapping monsters apart so packs do not merge into one blob.
    private func separate() {
        guard enemies.count > 1 else { return }
        for i in 0..<(enemies.count - 1) {
            for j in (i + 1)..<enemies.count {
                let d = enemies[j].pos - enemies[i].pos
                let want = (enemies[i].radius + enemies[j].radius) * 0.85
                guard d.length < want, d.length > 0.01 else { continue }
                let push = d.normalized * ((want - d.length) * 0.15)
                world.move(&enemies[j].pos, by: push, half: enemies[j].kind.half, flying: enemies[j].kind.flies)
                world.move(&enemies[i].pos, by: push * -1, half: enemies[i].kind.half, flying: enemies[i].kind.flies)
            }
        }
    }

    private func walk(_ e: inout Enemy, _ v: Vec2) -> Bool {
        if abs(v.x) > 0.05 { e.faceLeft = v.x < 0 }
        return world.move(&e.pos, by: v, half: e.kind.half, flying: e.kind.flies)
    }

    private func think(_ e: inout Enemy) {
        let to = player.body - e.body
        let dist = to.length
        let sees = dist < (e.summoned ? 400 : 165)
        if e.timer > 0 { e.timer -= 1 }
        if e.cooldown > 0 { e.cooldown -= 1 }
        if e.state == .spawning {
            if e.timer == 0 { e.state = .idle }
            return
        }
        switch e.kind {
        case .slime: slime(&e, to, sees)
        case .bat: bat(&e, to, dist, sees)
        case .husk: husk(&e, to, dist, sees)
        case .golem: golem(&e, to, dist, sees)
        case .king: king(&e, to, dist)
        }
    }

    private func wander(_ e: inout Enemy, speed: Float) {
        if e.timer == 0 {
            e.timer = 50 + rng.int(0..<70)
            let homeward = e.home - e.pos
            e.vel = homeward.length > 50 ? homeward.normalized * speed
                : rng.chance(0.4) ? .zero : Vec2(angle: rng.range(0, 2 * .pi), length: speed)
        }
        _ = walk(&e, e.vel)
    }

    private func slime(_ e: inout Enemy, _ to: Vec2, _ sees: Bool) {
        switch e.state {
        case .acting:
            let t = 1 - Float(e.timer) / 26
            e.z = sin(t * .pi) * 9
            _ = walk(&e, e.vel)
            if e.timer == 0 {
                e.z = 0
                e.state = .idle
                e.timer = sees ? difficulty.hurried(14 + rng.int(0..<16)) : 60 + rng.int(0..<90)
                dust(e.pos)
                // In the Cinderwood they are hot enough to leave something behind.
                if e.biome == .autumn, sees, rng.chance(0.6) { hazards.append(.embers(e.pos)) }
            }
        default:
            if e.timer == 0 {
                let dir = sees ? Vec2(angle: to.angle + rng.range(-0.35, 0.35))
                    : e.home.distance(to: e.pos) > 40 ? (e.home - e.pos).normalized : Vec2(angle: rng.range(0, 2 * .pi))
                e.vel = dir * (sees ? 1.65 : 0.7)
                e.state = .acting
                e.timer = 26
            }
        }
    }

    private func bat(_ e: inout Enemy, _ to: Vec2, _ dist: Float, _ sees: Bool) {
        e.z = 4 + sin(Float(e.age) * 0.12) * 2.5
        guard sees else { return wander(&e, speed: 0.5) }
        switch e.state {
        case .acting:
            _ = walk(&e, e.vel)
            if e.timer == 0 { e.state = .idle; e.cooldown = difficulty.hurried(45 + rng.int(0..<40)) }
        case .windup:
            _ = walk(&e, to.normalized * -0.5)
            if e.timer == 0 {
                e.vel = to.normalized * 2.7
                e.state = .acting
                e.timer = 34
                play(.squeak)
            }
        default:
            // Circle at a distance, waiting for an opening.
            let spin: Float = e.id.isMultiple(of: 2) ? 1 : -1
            let radial = to.normalized * ((dist - 58) * 0.03)
            _ = walk(&e, to.normalized.perpendicular * (0.95 * spin) + radial)
            if e.cooldown == 0 { e.state = .windup; e.timer = difficulty.hurried(18) }
        }
    }

    private func husk(_ e: inout Enemy, _ to: Vec2, _ dist: Float, _ sees: Bool) {
        guard sees else { return wander(&e, speed: 0.35) }
        switch e.state {
        case .windup:
            e.faceLeft = to.x < 0
            if e.timer == 0 {
                projectiles.append(Projectile(kind: .ember, pos: e.body, vel: to.normalized * (2 * difficulty.boltSpeed), life: 120, from: e.id))
                play(.shoot)
                e.state = .idle
                e.cooldown = difficulty.hurried(60 + rng.int(0..<30))
            }
        default:
            let dir = dist < 62 ? to.normalized * -0.75 : dist > 105 ? to.normalized * 0.6
                : to.normalized.perpendicular * (e.id.isMultiple(of: 2) ? 0.4 : -0.4)
            _ = walk(&e, dir)
            if e.cooldown == 0 && dist < 165 { e.state = .windup; e.timer = difficulty.hurried(26) }
        }
    }

    static let slamWindup = 44, slamRest = 72

    private func golem(_ e: inout Enemy, _ to: Vec2, _ dist: Float, _ sees: Bool) {
        guard sees else { return wander(&e, speed: 0.25) }
        switch e.state {
        case .windup:
            if e.timer == 0 && e.move == 1 {
                hazards.append(.ring(e.pos))
                e.state = .recovering
                e.timer = Self.slamRest
                play(.slam)
                burst(e.pos, "WXiC", count: 18, speed: 2.2)
            } else if e.timer == 0 {
                e.state = .acting
                e.timer = 42
                e.vel = to.normalized * 3
                play(.charge)
            }
        case .acting:
            if tick % 3 == 0 { dust(e.pos) }
            if walk(&e, e.vel) {
                e.state = .recovering
                e.timer = 75
                play(.thud)
                burst(e.body, "SsN", count: 10, speed: 1.5)
            } else if e.timer == 0 {
                e.state = .recovering
                e.timer = 28
            }
        case .recovering:
            if e.timer == 0 { e.state = .idle; e.cooldown = difficulty.hurried(35) }
        default:
            _ = walk(&e, to.normalized * 0.5)
            guard dist < 110 && e.cooldown == 0 else { return }
            // Up in the snow, it strikes the ground when someone is close. Whoever rolls through the ring finds it dazed.
            e.move = e.biome == .snow && dist < 54 ? 1 : 0
            e.state = .windup
            e.timer = difficulty.hurried(e.move == 1 ? Self.slamWindup : 30)
        }
    }

    // MARK: - Damage

    func hurt(enemy i: Int, damage: Int, from: Vec2, swing: Int) {
        enemies[i].lastSwing = swing
        // The king cannot be hurt while he is still arriving.
        if enemies[i].kind == .king && bossIntro > 0 { return }
        // A golem that has run itself dizzy has its guard down.
        let dazed = enemies[i].kind == .golem && enemies[i].state == .recovering
        let damage = player.charm == .glassHeart ? damage * 2 : damage
        enemies[i].hp -= dazed ? damage * 2 : damage
        enemies[i].flash = 7
        let dir = (enemies[i].body - from).normalized
        enemies[i].knock = dir * (3.8 * enemies[i].kind.lightness)
        if player.embers.contains(.snow) && enemies[i].kind != .king && rng.chance(0.5) { enemies[i].frozen = 70 }
        stopForHit(enemies[i].hp <= 0 ? 5 : 3)
        play(.hit)
        burst(enemies[i].body, "WYO", count: 6, speed: 1.8)
        if dazed {
            play(.crack)
            burst(enemies[i].body, "SsNn", count: 12, speed: 2.4)
        }
    }

    /// The two halves of a big slime hop apart. Only a spin catches them too.
    private func halves(_ e: Enemy) -> [Enemy] {
        let side = (e.body - player.body).normalized.perpendicular
        return [Float(-1), 1].map { s in
            var half = Enemy(id: nextEnemyID, kind: .slime, biome: e.biome, pos: e.pos)
            nextEnemyID += 1
            world.move(&half.pos, by: side * (6 * s), half: half.kind.half, flying: false)
            half.home = e.home
            half.shrine = e.shrine
            half.site = e.site
            half.hp = 2
            // It was there all along, so it does not have to grow.
            half.age = 30
            half.state = .acting
            half.timer = 26
            half.vel = side * (1.3 * s)
            half.faceLeft = half.vel.x < 0
            half.lastSwing = player.spinning ? -1 : e.lastSwing
            return half
        }
    }

    private func reapDead() {
        var born: [Enemy] = []
        for e in enemies where e.hp <= 0 {
            if e.big { born += halves(e) }
            stats.kills += 1
            switch e.kind {
            case .slime: play(.splat)
            case .bat: play(.flutter)
            case .husk: play(.rattle)
            case .golem, .king: play(.crumble)
            }
            let ramp: String = switch e.kind {
            case .slime: e.biome == .autumn ? "YyOo" : e.biome == .fen ? "WVvp" : e.biome == .snow ? "WZXx" : "lHwh"
            case .bat: "Vvpk"
            case .husk: "YOBb"
            case .golem: "SsNn"
            case .king: "WVvp"
            }
            burst(e.body, ramp, count: e.kind == .golem ? 26 : 16, speed: 2)
            if let s = e.spawn {
                world.spawns[s].alive = false
                world.spawns[s].readyAt = tick + 60 * 90
            }
            if e.kind == .king || e.big { continue }
            for _ in 0..<rng.int(e.kind.coins.lowerBound..<(e.kind.coins.upperBound + 1)) { drop(.coin, at: e.pos) }
        }
        let king = enemies.first { $0.kind == .king && $0.hp <= 0 }
        enemies.removeAll { $0.hp <= 0 }
        enemies += born
        if let king { kingFalls(king) }
    }
}
