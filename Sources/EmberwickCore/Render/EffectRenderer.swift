/// Pickups, projectiles, particles and weather.
extension PixelRenderer {
    func drawPickup(_ p: Pickup, _ cx: Int, _ cy: Int) {
        let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
        canvas.stand(at: y)
        defer { canvas.foot = Canvas.flat }
        lighting.contact(x, y, 3, 1)
        switch p.kind {
        case .heart: canvas.blit(ItemArt.heartFull, x - 4, y - 9 - Int(p.z), rise: p.rise)
        case .coin: canvas.blit((p.age / 10) & 3 == 3 ? ItemArt.coinThin : ItemArt.coin, x - 3, y - 7 - Int(p.z), rise: p.rise)
        case .purse:
            canvas.blit(ItemArt.purse, x - 5, y - 11 - Int(p.z))
            // It can be seen from afar, even at night.
            lights.append(Light(pos: p.pos, radius: 60, color: Light.lantern, strength: 1.2, casts: false))
        case .ember(let b):
            let bob = Int((sin(Float(tick) * 0.06) * 2).rounded())
            canvas.glowing { $0.blit(ItemArt.ember, x - 6, y - 14 - Int(p.z) + bob, remap: ItemArt.emberTints[b]) }
            lights.append(Light(pos: p.pos, radius: 96, color: Self.emberLight(b), strength: 1.6))
        }
    }

    func drawProjectiles(_ cx: Int, _ cy: Int) {
        canvas.glow = Pal.glowBit
        defer { canvas.glow = 0 }
        for p in projectiles {
            // They fly at chest height.
            let under = p.pos + Vec2(0, 8)
            let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
            let angle = p.vel.angle
            let sprite: Sprite, light: Light
            switch p.kind {
            case .ember:
                sprite = ProjectileArt.fireball(angle: angle, age: p.life)
                light = Light(pos: under, radius: 46, color: Light.fire, strength: 1.2)
            case .dark:
                sprite = ProjectileArt.darkOrb(angle: angle, age: p.life)
                light = Light(pos: under, radius: 36, color: Light.violet, strength: 1.2)
            case .returned:
                sprite = ProjectileArt.returned(angle: angle, age: p.life)
                light = Light(pos: under, radius: 54, color: Light.ice, strength: 1.4)
            case .flameWave:
                sprite = ProjectileArt.flameWave(angle: angle, age: p.life, strength: min(1, Float(p.life) / 12))
                light = Light(pos: under, radius: 62, color: Light.fire, strength: 1.4)
            }
            canvas.blit(sprite, x - sprite.width / 2, y - sprite.height / 2)
            lights.append(light)
            lighting.contact(x, y + 10, p.kind == .flameWave ? 7 : 4, 1)
        }
    }

    /// The king burns up from within.
    func drawFallenKing(_ cx: Int, _ cy: Int) {
        let t = Float(phaseTicks) / Float(Game.sunBursts), p = fallenKing.pos
        let x = Int(p.x.rounded()) - cx, y = Int(p.y.rounded()) - cy
        let s = ProjectileArt.burning(MonsterArt.king(fallenKing.power, after: nil, age: .max), t)
        canvas.stand(at: y)
        lighting.contact(x, y, 14, 3)
        canvas.blit(s, x - s.width / 2, y - s.height + 1 - Int(fallenHeight.rounded()))
        canvas.foot = Canvas.flat
    }

    /// The light that was inside him, until it rests in the lantern, and the morning it brings.
    func drawSun(_ cx: Int, _ cy: Int) {
        let gold = RGB(1.0, 0.80, 0.42), t = Float(phaseTicks), turn = Float(tick) * 0.012
        if phase == .kingFalls {
            let (pos, ground) = sun, since = t - Float(Game.sunBursts)
            let building = smoothstep(0, Float(Game.sunBursts), t), gone = smoothstep(0, 90, since)
            lights.append(Light(pos: ground, radius: lerp(92, 250, building), color: RGB.mix(Light.violet, Light.lantern, building),
                                strength: lerp(1.3, 2.2, building)))
            // Beams come from his body, not his feet.
            let swell: Float = since < 0 ? building * building : 1 + 0.5 * smoothstep(0, 12, since) * (1 - gone)
            lighting.addBeams(pos, radius: 60 + 220 * building, turn: turn, color: gold, strength: 1.8 * swell * (1 - gone * 0.75),
                              haze: 0.42 * swell * (1 - gone * 0.75))
            if since >= 0 { spread(ground, since, speed: 4.2, fadeBy: 95, gold) }
            // It shows through him before it is free.
            let inside = 8 * smoothstep(50, Float(Game.sunBursts), t), landing = smoothstep(Float(Game.sunLeaves), Float(Game.sunLands), t)
            let radius = lerp(inside + 7 * smoothstep(0, 14, since), 6, landing)
            guard radius > 1 else { return }
            let s = ProjectileArt.sun(radius: radius, age: tick)
            canvas.glowing { $0.blit(s, Int(pos.x.rounded()) - cx - s.width / 2, Int(pos.y.rounded()) - cy - s.height / 2) }
        } else if phase == .victory {
            let fade = 1 - smoothstep(40, 230, t)
            // Picks up where the flying sun's beams left off.
            let power = lerp(0.25, 1, smoothstep(0, 24, t)) * fade
            lighting.addBeams(lanternPos - Vec2(0, 42), radius: 280, turn: turn, color: gold, strength: 1.8 * power, haze: 0.42 * power)
            spread(lanternPos, t, speed: 2.6, fadeBy: 170, gold)
        }
    }

    /// A wave of light rolling outward over the ground.
    private func spread(_ p: Vec2, _ age: Float, speed: Float, fadeBy: Float, _ color: RGB) {
        let power = smoothstep(0, 8, age) * (1 - smoothstep(fadeBy * 0.35, fadeBy, age))
        lighting.addRing(p, radius: age * speed, width: 26 + age * 0.35, color: color, strength: 2.4 * power, haze: 0.35 * power)
    }

    private static let sparks = Set(Pal.ramp("oOyYvV"))

    func drawParticles(_ cx: Int, _ cy: Int) {
        for p in particles {
            let c = p.ramp[min(p.ramp.count - 1, (p.maxLife - p.life) * p.ramp.count / max(1, p.maxLife))]
            let size = p.life < p.maxLife / 3 ? 1 : p.size
            canvas.glow = Self.sparks.contains(c) ? Pal.glowBit : 0
            canvas.rect(Int(p.pos.x) - cx, Int(p.pos.y - p.z) - cy, size, size, c)
        }
        canvas.glow = 0
    }

    /// Stateless ambience: every flake's position is a function of the tick.
    func drawWeather(_ cx: Int, _ cy: Int) {
        let biome = phase == .title ? Biome.meadow : world.biome(Tile(camera))
        let night = ambient.g < 0.6
        let noise = Noise(seed: 4242)
        let t = Float(tick)
        func wrap(_ v: Float, _ n: Int) -> Int {
            let m = v.truncatingRemainder(dividingBy: Float(n))
            return Int(m < 0 ? m + Float(n) : m)
        }
        // A larger view gets more of them, not thinner weather.
        let count = biome == .snow ? 110 : biome == .autumn ? 26 : night ? 16 : 0
        for i in 0..<(count * viewWidth * viewHeight / (Game.width * Game.height)) {
            let a = noise.cell(i, 1), b = noise.cell(i, 2), s = noise.cell(i, 3)
            let w = canvas.width + 20, h = canvas.height + 20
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

    /// Drawn into the world, not the interface, so that it stays put over its
    /// subject while the camera glides.
    func drawPrompt(_ cx: Int, _ cy: Int) {
        guard let p = prompt else { return }
        canvas.blit(p.sign, Int(p.foot.x) - cx - p.sign.width / 2, Int(p.foot.y - p.height) - cy - p.sign.height)
    }
}
