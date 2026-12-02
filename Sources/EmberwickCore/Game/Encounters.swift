import Foundation

/// Shrine arenas and the final boss.
extension Game {
    private func waves(for b: Biome) -> [[EnemyKind]] {
        // Each shrine cleansed makes the next one a little worse.
        let extra = player.embers.count
        var w: [[EnemyKind]] = switch b {
        case .autumn: [[.slime, .slime, .slime], [.bat, .bat, .slime, .slime], [.husk, .husk, .slime], [.husk, .husk, .bat, .bat, .slime]]
        case .fen: [[.slime, .slime, .husk], [.husk, .husk, .bat, .bat], [.slime, .slime, .slime, .slime, .slime], [.husk, .husk, .husk, .bat, .slime]]
        default: [[.bat, .bat, .bat], [.golem, .slime, .slime], [.bat, .bat, .bat, .husk], [.golem, .golem, .bat]]
        }
        for k in 0..<extra { w[w.count - 1 - k].append(k == 0 ? .bat : .slime) }
        return w
    }

    func updateShrines() {
        if let s = activeShrine {
            guard enemies.isEmpty else { return }
            if waveDelay > 0 { waveDelay -= 1; return }
            let plan = waves(for: world.shrines[s].biome)
            if wave < plan.count {
                for (k, kind) in plan[wave].enumerated() {
                    let a = Float(k) / Float(plan[wave].count) * 2 * .pi + rng.range(0, 1)
                    var p = world.shrines[s].center.center + Vec2(angle: a, length: 58)
                    // Never materialise on top of the player.
                    if p.distance(to: player.pos) < 45 { p = world.shrines[s].center.center + Vec2(angle: a + .pi, length: 58) }
                    let e = spawn(kind, biome: world.shrines[s].biome, at: p)
                    enemies[e].shrine = s
                    enemies[e].state = .spawning
                    enemies[e].timer = 45
                }
                wave += 1
                waveDelay = 40
                play(.summon)
            } else {
                clearShrine(s)
            }
            return
        }
        for s in world.shrines.indices where !world.shrines[s].cleared {
            let c = world.shrines[s].center.center
            guard player.pos.distance(to: c) < 72 else { continue }
            activeShrine = s
            wave = 0
            waveDelay = 50
            for e in enemies { if let k = e.spawn { world.spawns[k].alive = false } }
            enemies.removeAll()
            world.setGates(shrine: s, closed: true)
            showBanner("The shrine stirs", "Survive")
            play(.gate)
            shake = 5
        }
    }

    private func clearShrine(_ s: Int) {
        world.shrines[s].cleared = true
        world.setGates(shrine: s, closed: false)
        activeShrine = nil
        let c = world.shrines[s].center.center
        pickups.append(Pickup(kind: .ember(world.shrines[s].biome), pos: c + Vec2(0, 14), vel: .zero, z: 24, vz: 0))
        burst(c + Vec2(0, -12), "WYyO", count: 40, speed: 2.4)
        showBanner("Shrine cleansed", "Claim the ember")
        play(.gate)
        shake = 6
    }

    func gainEmber(_ b: Biome) {
        player.embers.insert(b)
        player.holding = b
        player.maxHP += 2
        player.hp = player.maxHP
        play(.fanfare)
        burst(player.body, "WYyO", count: 40, speed: 2.2)
        let (name, power): (String, String) = switch b {
        case .autumn: ("Cinder Ember", "Your sword throws a wave of flame with every swing.")
        case .fen: ("Thorn Ember", "Your roll is wreathed in briars, and wounds whatever it passes through.")
        default: ("Rime Ember", "Your strikes may freeze a foe where it stands.")
        }
        let left = 3 - player.embers.count
        say(name, [power, left == 0 ? "All three embers burn in your lantern. Return to the Great Lantern in Wickhollow."
            : "Your lantern burns brighter. \(left) more ember\(left == 1 ? "" : "s") to find."])
    }

    // MARK: - The Hollow King

    func touchLantern() {
        if lanternLit { return say("Great Lantern", ["It is warm to the touch."]) }
        if player.embers.count < 3 {
            return say("Great Lantern", ["Cold iron and old soot. Three sockets sit empty beneath the cage.",
                                         "Embers placed: \(player.embers.count) of 3."])
        }
        say("Great Lantern", ["Three embers pull toward three sockets. Something in the dark is holding its breath.",
                              "Light the Great Lantern?"], offer: .lightLantern)
    }

    func beginBoss() {
        bossActive = true
        bossIntro = 150
        for e in enemies { if let k = e.spawn { world.spawns[k].alive = false } }
        enemies.removeAll()
        player.hp = player.maxHP
        let e = spawn(.king, biome: .meadow, at: world.village.center + Vec2(0, -70))
        enemies[e].cooldown = 60
        showBanner("The Hollow King", "He who drank the sun")
        play(.roar)
        shake = 10
    }

    func updateBoss() {
        guard bossActive else { return }
        if bossIntro > 0 {
            bossIntro -= 1
            if bossIntro % 4 == 0, let k = enemies.first(where: { $0.kind == .king }) { burst(k.body, "Vvpk", count: 3, speed: 2) }
        }
        if tick % 3 == 0 {
            let a = rng.range(0, 2 * .pi)
            let p = world.village.center + Vec2(angle: a, length: 8.9 * 16)
            particles.append(Particle(pos: p, vel: Vec2(0, 0), z: 0, vz: 0.5, life: 50, maxLife: 50, ramp: Pal.ramp("Vvpk"), size: 2))
        }
    }

    /// Cycle of three attacks; below half health they come faster and denser.
    func king(_ e: inout Enemy, _ to: Vec2, _ dist: Float) {
        e.z = 3 + sin(Float(e.age) * 0.05) * 3
        e.faceLeft = false
        if bossIntro > 0 { return }
        let enraged = e.hp * 2 < e.kind.maxHP
        switch e.state {
        case .windup:
            if tick % 3 == 0 { burst(e.body, "Vvp", count: 1, speed: 1.5) }
            guard e.timer == 0 else { return }
            e.state = .acting
            switch e.move {
            case 0:
                let n = enraged ? 18 : 14
                let offset = rng.range(0, 1)
                for k in 0..<n {
                    let v = Vec2(angle: (Float(k) + offset) / Float(n) * 2 * .pi, length: 1.35)
                    projectiles.append(Projectile(kind: .dark, pos: e.body, vel: v, life: 150))
                }
                play(.shoot)
                e.timer = 25
            case 1:
                e.vel = to.normalized * (enraged ? 3.5 : 3)
                e.timer = 38
                play(.charge)
            default:
                e.timer = enraged ? 100 : 72
            }
        case .acting:
            if e.move == 1 {
                e.pos += e.vel
                if tick % 2 == 0 { burst(e.body, "vpk", count: 2, speed: 0.6) }
            } else if e.move == 2 && e.timer % 9 == 0 {
                // A slow spiral aimed roughly at the player.
                let a = to.angle + sin(Float(e.timer) * 0.11) * 0.7
                projectiles.append(Projectile(kind: .dark, pos: e.body, vel: Vec2(angle: a, length: 1.9), life: 120))
                play(.shoot)
            }
            if e.timer == 0 {
                e.state = .recovering
                e.timer = enraged ? 32 : 55
                if enraged && e.move == 0 && enemies.count < 3 {
                    let s = spawn(.slime, biome: .fen, at: e.pos)
                    enemies[s].state = .spawning
                    enemies[s].timer = 40
                    enemies[s].shrine = 0
                }
            }
        case .recovering:
            if e.timer == 0 { e.state = .idle; e.cooldown = enraged ? 35 : 60 }
        default:
            let drift = dist > 60 ? to.normalized * 0.9 : to.normalized.perpendicular * 0.7
            e.pos += drift
            if e.cooldown == 0 {
                e.move = (e.move + 1 + (rng.chance(0.3) ? 1 : 0)) % 3
                e.state = .windup
                e.timer = enraged ? 26 : 36
            }
        }
        let c = world.village.center, d = e.pos - c
        if d.length > 100 { e.pos = c + d.normalized * 100 }
    }
}
