/// Pickups, projectiles, particles and weather.
extension Game {
    func drawPickup(_ p: Pickup, _ cx: Int, _ cy: Int) {
        let x = Int(p.pos.x) - cx, y = Int(p.pos.y) - cy
        if p.fading && (p.age / 5) & 1 == 0 { return }
        canvas.stand(at: y)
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

    func drawProjectiles(_ cx: Int, _ cy: Int) {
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
