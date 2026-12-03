/// Projectiles, pickups and particles.
extension Game {
    func updateProjectiles() {
        for i in projectiles.indices {
            projectiles[i].life -= 1
            projectiles[i].pos += projectiles[i].vel
            if projectiles[i].kind == .returned { homeIn(&projectiles[i]) }
            let p = projectiles[i]
            if p.kind == .returned {
                if let j = enemies.firstIndex(where: { $0.state != .spawning && $0.body.distance(to: p.pos) < $0.kind.radius + p.radius + 2 }) {
                    // Not part of any swing, so the sword can still hit as well.
                    hurt(enemy: j, damage: p.damage, from: p.pos - p.vel * 4, swing: enemies[j].lastSwing)
                    projectiles[i].life = 0
                    burst(p.pos, "WiC", count: 12, speed: 2)
                } else if tick % 2 == 0 {
                    particles.append(Particle(pos: p.pos, vel: .zero, life: 14, maxLife: 14, ramp: Pal.ramp("WiC")))
                }
            } else if p.friendly {
                // A wave shares its swing's number, so only one of the two can connect. Up close that is the wave, as hard as the blade.
                for j in enemies.indices where enemies[j].lastSwing != p.swing && enemies[j].state != .spawning {
                    if enemies[j].body.distance(to: p.pos) < enemies[j].kind.radius + p.radius {
                        let near = enemies[j].body.distance(to: player.body) < Self.swordReach + enemies[j].kind.radius
                        hurt(enemy: j, damage: near ? player.damage : p.damage, from: p.pos - p.vel * 4, swing: p.swing)
                    }
                }
                cutGrass(at: p.pos + Vec2(0, 8))
                if tick % 2 == 0 { burst(p.pos, "YOo", count: 1, speed: 0.5) }
            } else {
                if p.pos.distance(to: player.body) < p.radius + 4 && player.invulnerable == 0 {
                    hurtPlayer(p.damage, from: p.pos - p.vel * 6)
                    projectiles[i].life = 0
                }
                if tick % 4 == 0 {
                    particles.append(Particle(pos: p.pos, vel: .zero, life: 14, maxLife: 14, ramp: Pal.ramp(p.kind == .dark ? "Vvp" : "yOo")))
                }
            }
            // Projectiles fly at chest height; test the ground beneath them.
            if world.blocked(p.pos + Vec2(0, 8), half: Vec2(1, 1), flying: true) {
                projectiles[i].life = 0
                burst(p.pos, p.kind == .dark ? "Vvp" : p.kind == .returned ? "WiC" : "YOo", count: 5, speed: 1)
            }
        }
        projectiles.removeAll { $0.life <= 0 }
    }

    /// Whoever threw it has moved a little since.
    private func homeIn(_ p: inout Projectile) {
        guard let e = enemies.first(where: { $0.id == p.from }) else { return }
        p.vel = (p.vel + (e.body - p.pos).normalized * 0.4).normalized * Self.returnSpeed
    }

    func drop(_ kind: Pickup.Kind, at p: Vec2) {
        pickups.append(Pickup(kind: kind, pos: p, vel: Vec2(angle: rng.range(0, 2 * .pi), length: rng.range(0.3, 1.1))))
    }

    func updatePickups() {
        var claimed: [Biome] = []
        for i in pickups.indices {
            pickups[i].age += 1
            var p = pickups[i]
            if !p.isEmber {
                p.vz -= 0.12
                p.z += p.vz
                if p.z < 0 { p.z = 0; p.vz = -p.vz * 0.5; p.vel *= 0.6 }
                world.move(&p.pos, by: p.vel, half: Vec2(2, 2))
                p.vel *= 0.95
            } else {
                p.z = max(6, p.z - 0.3)
            }
            let to = player.pos - p.pos
            if p.age > p.wait && to.length < 34 && !p.isEmber { p.pos += to.normalized * 2.2 }
            if p.age > p.wait && to.length < 11 {
                p.age = -1
                switch p.kind {
                case .heart: player.hp = min(player.maxHP, player.hp + 2); play(.heal)
                case .coin: player.coins += 1; stats.earned += 1; play(.coin)
                case .ember(let b): claimed.append(b)
                case .purse(let coins):
                    player.coins += coins
                    play(.chest)
                    showBanner("\(coins) glimmers", "are yours again")
                }
                burst(p.pos, "WY", count: 4, speed: 0.8)
            }
            pickups[i] = p
        }
        pickups.removeAll { $0.age < 0 || !$0.lasts && $0.age > Pickup.lifetime }
        for b in claimed { gainEmber(b) }
    }

    func burst(_ p: Vec2, _ ramp: String, count: Int, speed: Float) {
        let colors = Pal.ramp(ramp)
        for _ in 0..<count where particles.count < 600 {
            let life = 14 + rng.int(0..<18)
            particles.append(Particle(pos: p, vel: Vec2(angle: rng.range(0, 2 * .pi), length: speed * rng.range(0.2, 1)),
                                      life: life, maxLife: life, ramp: colors, size: rng.chance(0.4) ? 2 : 1))
        }
    }

    func dust(_ p: Vec2) {
        particles.append(Particle(pos: p + Vec2(rng.range(-3, 3), 0), vel: Vec2(rng.range(-0.3, 0.3), -0.2),
                                  life: 16, maxLife: 16, ramp: Pal.ramp("Ssj"), size: 2))
    }

    func updateParticles() {
        for i in particles.indices {
            particles[i].life -= 1
            particles[i].pos += particles[i].vel
            particles[i].vel *= 0.93
            particles[i].z += particles[i].vz
        }
        particles.removeAll { $0.life <= 0 }
    }
}
