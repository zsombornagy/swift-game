/// What lies on the ground and hurts. All of it is drawn under whoever stands there.
extension PixelRenderer {
    func drawHazards(_ cx: Int, _ cy: Int) {
        for h in hazards {
            switch h.kind {
            case .frost: drawFrost(h, cx, cy)
            }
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
