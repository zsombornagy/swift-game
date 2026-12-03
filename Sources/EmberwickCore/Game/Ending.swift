/// What happens once the Hollow King is beaten: the sun he drank burns its way
/// out of him, flies to the Great Lantern and brings the morning back.
extension Game {
    /// Steps into `.kingFalls` at which he bursts, the sun sets off, and it reaches the lantern.
    static let sunBursts = 150, sunLeaves = 205, sunLands = 275
    /// Steps into `.victory` during which the night turns into morning.
    private static let dawn: (from: Float, to: Float) = (20, 230)

    /// The flame's place in the Great Lantern, and the foot of it.
    private var lanternFlame: Vec2 { world.village.center + Vec2(0, -36) }
    private var lanternFoot: Vec2 { world.village.center + Vec2(0, 2) }

    /// How high the king hangs, rising slowly while he burns.
    var fallenHeight: Float { lerp(fallenKing.z, 22, smoothstep(0, Float(Self.sunBursts), Float(phaseTicks))) }

    /// Where the sun is, and the ground beneath it.
    var sun: (pos: Vec2, ground: Vec2) {
        let start = fallenKing.pos + Vec2(0, -EnemyKind.king.bodyHeight - fallenHeight)
        let t = smoothstep(Float(Self.sunLeaves), Float(Self.sunLands), Float(phaseTicks))
        return (start + (lanternFlame - start) * t - Vec2(0, sin(t * .pi) * 34), fallenKing.pos + (lanternFoot - fallenKing.pos) * t)
    }

    /// How far the morning has spread from the lantern.
    var dawnReach: Float { phase == .victory ? Float(phaseTicks) * 2.6 : .infinity }

    func kingFalls(_ king: Enemy) {
        fallenKing = (king.pos, king.z, king.power)
        stats.king = stats.ticks
        for e in enemies where e.kind != .king { burst(e.body, "WYyO", count: 12, speed: 1.5) }
        for p in projectiles { burst(p.pos, "WYyO", count: 5, speed: 1) }
        dismissEnemies()
        projectiles.removeAll()
        hazards.removeAll()
        // He may have taken the last heart with his final blow.
        player.hp = player.maxHP
        player.swing = 0
        player.attackBuffer = 0
        player.roll = 0
        player.drinking = 0
        player.hurtFlash = 0
        player.knock = .zero
        player.moving = false
        player.facing = Facing(king.pos - player.pos, current: player.facing)
        play(.roar)
        play(.unravel)
        enter(.kingFalls)
    }

    func updateKingFalls() {
        updateParticles()
        let at = sun.pos, t = phaseTicks
        if t < Self.sunBursts {
            // Sparks leak out of him, more and more of them.
            if rng.chance(0.15 + 0.85 * Float(t) / Float(Self.sunBursts)) { fling(at, count: 2, speed: 0.6...2.2, life: 25...50) }
        } else if t == Self.sunBursts {
            play(.sunburst)
            fling(at, count: 260, speed: 1...9, life: 45...110)
        } else if t > Self.sunLeaves {
            fling(at, count: 2, speed: 0.1...0.7, life: 20...45)
        }
        if t == Self.sunLands {
            fling(lanternFlame, count: 140, speed: 0.6...5, life: 40...90)
            win()
        }
    }

    private func fling(_ p: Vec2, count: Int, speed: ClosedRange<Float>, life: ClosedRange<Float>) {
        for _ in 0..<count where particles.count < 600 {
            let n = Int(rng.range(life.lowerBound, life.upperBound))
            let v = Vec2(angle: rng.range(0, 2 * .pi), length: rng.range(speed.lowerBound, speed.upperBound))
            particles.append(Particle(pos: p, vel: v, vz: rng.range(0, 0.35), life: n, maxLife: n, ramp: Pal.ramp("WYYyyOo"), size: rng.chance(0.5) ? 2 : 1))
        }
    }

    func win() {
        lanternLit = true
        bossActive = false
        play(.victory)
        enter(.victory)
    }

    func updateVictory() {
        updateParticles()
        // A whole night passes in a few seconds, so that shadows swing and lamps go out.
        if bossNight {
            timeOfDay = 0.30 * smoothstep(Self.dawn.from, Self.dawn.to, Float(phaseTicks))
            if Float(phaseTicks) >= Self.dawn.to { bossNight = false }
        }
        updateAmbient()
        if tick % 5 == 0 {
            particles.append(Particle(pos: lanternPos + Vec2(rng.range(-8, 8), -48), vel: Vec2(rng.range(-0.8, 0.8), rng.range(-1.2, -0.3)),
                                      life: 90, maxLife: 90, ramp: Pal.ramp("WYyOo"), size: 2))
        }
    }
}
