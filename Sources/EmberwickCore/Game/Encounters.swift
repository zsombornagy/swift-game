/// Shrine arenas and the final boss.
extension Game {
    private func waves(for b: Biome) -> [[EnemyKind]] {
        // Each shrine cleansed makes every wave of the next one worse.
        let found = player.embers.count, extra = found + difficulty.crowd
        var w: [[EnemyKind]] = switch b {
        case .autumn: [[.slime, .slime, .slime, .bat, .bat], [.bat, .bat, .bat, .slime, .slime, .husk], [.husk, .husk, .husk, .slime, .slime], [.husk, .husk, .husk, .husk, .bat, .bat, .golem]]
        case .fen: [[.slime, .slime, .slime, .husk, .husk], [.husk, .husk, .husk, .bat, .bat, .bat], [.slime, .slime, .slime, .slime, .slime, .husk, .husk], [.husk, .husk, .husk, .husk, .bat, .slime, .golem]]
        default: [[.bat, .bat, .bat, .bat, .slime], [.golem, .slime, .slime, .slime, .bat], [.bat, .bat, .bat, .husk, .husk, .husk], [.golem, .golem, .golem, .bat, .bat]]
        }
        // Whoever comes to their first shrine may still have a blunt sword.
        if found == 0 { for k in w.indices { w[k].removeLast() } }
        for k in w.indices { for n in 0..<extra { w[k].append(n == 0 ? .bat : .husk) } }
        return w
    }

    func updateShrines() {
        if let s = activeShrine {
            let plan = waves(for: world.shrines[s].biome)
            // The next wave does not wait for the last straggler, so there is no pause to recover in.
            guard enemies.count <= (wave < plan.count ? 1 : 0) else { return }
            if waveDelay > 0 { waveDelay -= 1; return }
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
            dismissEnemies()
            world.setGates(shrine: s, closed: true)
            showBanner("The shrine stirs", "Survive")
            play(.gate)
        }
    }

    private func clearShrine(_ s: Int) {
        world.shrines[s].cleared = true
        stats.shrines[world.shrines[s].biome] = stats.ticks
        world.setGates(shrine: s, closed: false)
        activeShrine = nil
        calmHazards()
        let c = world.shrines[s].center.center
        pickups.append(Pickup(kind: .ember(world.shrines[s].biome), pos: c + Vec2(0, 14), vel: .zero, z: 24, vz: 0))
        burst(c + Vec2(0, -12), "WYyO", count: 40, speed: 2.4)
        showBanner("Shrine cleansed", "Claim the ember")
        play(.gate)
        play(.cleansed)
    }

    func gainEmber(_ b: Biome) {
        player.embers.insert(b)
        player.holding = b
        gainHeart()
        play(.fanfare)
        burst(player.body, "WYyO", count: 40, speed: 2.2)
        let (name, power): (String, String) = switch b {
        case .autumn: ("Cinder Ember", "Your sword throws a wave of flame with every swing.")
        case .fen: ("Thorn Ember", "Your roll is wreathed in briars, and wounds whatever it passes through.")
        default: ("Rime Ember", "Your strikes may freeze a foe where it stands.")
        }
        let left = 3 - player.embers.count
        say(name, [power, "It gives you one more heart, for good.", left == 0 ? "All three embers burn in your lantern. Return to the Great Lantern in Wickhollow."
            : "Your lantern burns brighter. \(left) more ember\(left == 1 ? "" : "s") to find."], news: heartNews)
    }

    // MARK: - The Hollow King

    func touchLantern() {
        if lanternLit || player.embers.count < 3 {
            let pages = lanternLit ? ["It is warm to the touch."]
                : ["Cold iron and old soot. Three sockets sit empty beneath the cage.", "Embers placed: \(player.embers.count) of 3."]
            return player.charms.isEmpty ? say("Great Lantern", pages) : askForCharm(after: pages)
        }
        say("Great Lantern", ["Three embers pull toward three sockets. Something in the dark is holding its breath.",
                              "Light the Great Lantern?"], offer: .lightLantern)
    }

    func beginBoss() {
        bossActive = true
        bossIntro = 150
        bossNight = true
        dismissEnemies()
        player.hp = player.maxHP
        let e = spawn(.king, biome: .meadow, at: world.village.center + Vec2(0, -70))
        enemies[e].cooldown = 60
        showBanner("The Hollow King", "He who drank the sun")
        play(.roar)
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

    /// What he does with the embers he once carried off. Every fifth of his health below three brings the next.
    private func power(_ e: Enemy) -> Biome? {
        let fifths = e.hp * 5
        return fifths >= e.fullHP * 3 ? nil : fifths >= e.fullHP * 2 ? .autumn : fifths >= e.fullHP ? .fen : .snow
    }

    static let powerColors: [Biome: String] = [.autumn: "YyOo", .fen: "lHwh", .snow: "WiCU"]

    private func turn(_ e: inout Enemy, to b: Biome) {
        e.powerBefore = e.power
        e.power = b
        e.powerAge = 0
        // A moment to breathe and to look, and then the new one comes first.
        e.state = .recovering
        e.timer = 70
        e.move = 2
        calmHazards()
        play(.roar)
        burst(e.body, Self.powerColors[b] ?? "Vvp", count: 40, speed: 2.6)
        switch b {
        case .autumn: showBanner("Stolen fire", "Keep moving")
        case .fen: showBanner("Stolen thorns", "Cut your way out")
        default: showBanner("Stolen frost", "Roll through it")
        }
    }

    /// The same dangers as in the three lands, only more of them.
    private func usePower(_ e: Enemy) {
        switch e.power {
        case .autumn:
            // Where the player stands now, six times over.
            if e.timer % 15 == 0 { hazards.append(.embers(player.pos)); play(.shoot) }
        case .fen:
            // Three rows grow toward the player.
            guard e.timer % 5 == 0 else { return }
            let far = Float(22 + (50 - e.timer) / 5 * 15)
            for side in [Float(-0.5), 0, 0.5] {
                let p = e.pos + Vec2(angle: e.vel.angle + side, length: far)
                if !world.blocked(p, half: Player.half, flying: false) { hazards.append(.thorns(p)) }
            }
            play(.cut)
        case .snow:
            if e.timer % 46 == 8 {
                hazards.append(.ring(e.pos))
                play(.slam)
                burst(e.pos, "WXiC", count: 18, speed: 2.2)
            }
        case .meadow, nil: break
        }
    }

    /// Cycle of three attacks. Below three fifths of his health they come faster and denser, and a fourth joins them, which changes.
    func king(_ e: inout Enemy, _ to: Vec2, _ dist: Float) {
        e.z = 3 + sin(Float(e.age) * 0.05) * 3
        e.faceLeft = false
        if bossIntro > 0 { return }
        let due = power(e), enraged = due != nil
        e.powerAge += 1
        if let due, due != e.power { turn(&e, to: due) }
        switch e.state {
        case .windup:
            if tick % 3 == 0 { burst(e.body, e.power.flatMap { Self.powerColors[$0] } ?? "Vvp", count: 1, speed: 1.5) }
            guard e.timer == 0 else { return }
            e.state = .acting
            switch e.move {
            case 0:
                let n = (enraged ? 20 : 16) + difficulty.crowd * 2
                let offset = rng.range(0, 1)
                for k in 0..<n {
                    let v = Vec2(angle: (Float(k) + offset) / Float(n) * 2 * .pi, length: 1.5 * difficulty.boltSpeed)
                    projectiles.append(Projectile(kind: .dark, pos: e.body, vel: v, life: 150, from: e.id))
                }
                play(.dark)
                e.timer = 25
            case 1:
                e.vel = to.normalized * (enraged ? 3.8 : 3.3)
                e.timer = 38
                play(.charge)
            case 2: e.timer = enraged ? 110 : 80
            default:
                e.vel = to.normalized
                e.timer = e.power == .autumn ? 90 : e.power == .fen ? 51 : 101
            }
        case .acting:
            if e.move == 1 {
                e.pos += e.vel
                if tick % 2 == 0 { burst(e.body, "vpk", count: 2, speed: 0.6) }
                if e.power == .autumn && e.timer % 9 == 4 { hazards.append(.embers(e.pos)) }
            } else if e.move == 2 && e.timer % 9 == 0 {
                // A slow spiral aimed roughly at the player.
                let a = to.angle + sin(Float(e.timer) * 0.11) * 0.7
                projectiles.append(Projectile(kind: .dark, pos: e.body, vel: Vec2(angle: a, length: 2.1 * difficulty.boltSpeed), life: 120, from: e.id))
                play(.dark)
            } else if e.move == 3 {
                usePower(e)
            }
            if e.timer == 0 {
                e.state = .recovering
                e.timer = difficulty.hurried(enraged ? 26 : 45)
                if enraged && e.move == 0 && enemies.count < 3 {
                    let s = spawn(.slime, biome: e.power ?? .fen, at: e.pos)
                    if e.power == .fen { enemies[s].grow() }
                    enemies[s].state = .spawning
                    enemies[s].timer = 40
                    enemies[s].shrine = 0
                }
            }
        case .recovering:
            if e.timer == 0 { e.state = .idle; e.cooldown = difficulty.hurried(enraged ? 25 : 45) }
        default:
            let drift = dist > 60 ? to.normalized * 0.9 : to.normalized.perpendicular * 0.7
            e.pos += drift
            if e.cooldown == 0 {
                // Right after a change the new power is certain.
                let skips = e.powerAge > 130 && rng.chance(0.3)
                e.move = (e.move + (skips ? 2 : 1)) % (enraged ? 4 : 3)
                e.state = .windup
                e.timer = difficulty.hurried(enraged ? 24 : 32)
            }
        }
        let c = world.village.center, d = e.pos - c
        if d.length > 100 { e.pos = c + d.normalized * 100 }
    }
}
