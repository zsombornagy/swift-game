/// What lies on the ground and hurts. All of it is drawn under whoever stands there.
extension PixelRenderer {
    func drawHazards(_ cx: Int, _ cy: Int) {
        for h in hazards {
            switch h.kind {
            case .frost: drawFrost(h, cx, cy)
            case .embers: drawEmbers(h, cx, cy)
            // They stand, so they are drawn in between the people.
            case .thorns: break
            }
        }
    }

    func drawThorns(_ h: Hazard, _ cx: Int, _ cy: Int) {
        let x = Int(h.pos.x.rounded()), y = Int(h.pos.y.rounded()) + 6
        drawBriar(x - cx, y - cy, flip: x & 1 == 0, grown: h.grown)
    }

    /// A patch of coals on scorched ground, with small flames.
    func drawEmbers(_ h: Hazard, _ cx: Int, _ cy: Int) {
        let x0 = Int(h.pos.x.rounded()), y0 = Int(h.pos.y.rounded()), power = h.strength, heat = h.heat
        guard power > 0.02 else { return }
        lights.append(Light(pos: h.pos, radius: 34, color: Light.fire, strength: heat, casts: false))
        let noise = Noise(seed: 718), coals = Pal.ramp("KdRoOy"), r = h.radius * (0.4 + 0.6 * power)
        for dy in -12...12 {
            for dx in -14...14 {
                let x = x0 + dx, y = y0 + dy
                // Each coal breathes at its own time.
                let rim = (Float(dx * dx) / 1.25 + Float(dy * dy) * 1.15).squareRoot() / r + (noise.value(Float(x) * 0.28, Float(y) * 0.28) - 0.5) * 0.6
                guard rim < 1 else { continue }
                let lump = noise.cell(x >> 1, y >> 1), breath = sin(Float(tick) * 0.05 + lump * 6.28) * 0.12
                let hot = (1 - rim) * 0.7 + lump * 0.65 - 0.25 + breath
                let k = Int(clamp(hot * heat * 6, 0, 5))
                canvas.glow = k > 1 ? Pal.glowBit : 0
                canvas.set(x - cx, y - cy, coals[k])
            }
        }
        canvas.glow = 0
        guard heat > 0.3 else { return }
        for k in 0..<3 {
            let a = noise.cell(x0 + k, y0) * 2 + Float(k) * 2.1, x = x0 - cx + Int(cos(a) * 6), y = y0 - cy + Int(sin(a) * 4)
            flame(x, y, heat > 0.8 && k == 0 ? 1 : 0, seed: x0 + k * 7)
        }
    }

    /// Splinters of ice break out of the ground in a ring that widens.
    func drawFrost(_ h: Hazard, _ cx: Int, _ cy: Int) {
        let o = h.pos - Vec2(Float(cx), Float(cy)), r = h.radius, power = h.strength
        guard power > 0.02 else { return }
        lighting.addRing(h.pos, radius: r, width: 16, color: Light.ice, strength: 1.3 * power, haze: 0.12 * power)
        let colors = Pal.ramp("WiCU"), noise = Noise(seed: 717)
        canvas.glow = Pal.glowBit
        defer { canvas.glow = 0 }
        let steps = Int(r * 9)
        for k in 0..<steps {
            let a = Float(k) / Float(steps) * 2 * .pi, way = Vec2(angle: a)
            let thick = (3 + 5 * noise.value(cos(a) * 9 + 20, sin(a) * 9 + 20)) * power
            var d: Float = 0
            while d < thick {
                let q = o + way * (r - d)
                canvas.set(Int(q.x.rounded(.down)), Int(q.y.rounded(.down)), colors[min(3, Int(d / thick * 4))])
                d += 0.7
            }
        }
        for k in 0..<30 {
            let a = (Float(k) + noise.cell(k, 3) * 0.6) / 30 * 2 * .pi, q = o + Vec2(angle: a, length: r)
            let x = Int(q.x.rounded()), y = Int(q.y.rounded()), tall = Int(((4 + noise.cell(k, 5) * 6) * power).rounded())
            guard tall > 1 else { continue }
            canvas.rect(x - 1, y - tall * 2 / 3, 3, tall * 2 / 3 + 1, colors[2])
            canvas.rect(x, y - tall, 1, tall + 1, colors[0])
            canvas.rect(x - 1, y - tall / 2, 1, tall / 2, colors[1])
        }
    }
}
