/// The round walls of the shrines, the thorns in the gate and the runes on the floor.
extension Game {
    static func shrineColors(_ b: Biome) -> [UInt8] { Pal.ramp(b == .fen ? "GHl" : b == .snow ? "cCi" : "oOy") }

    /// Runes lit so far: two for every wave beaten, all of them once cleansed.
    func runesLit(_ s: Int) -> Int {
        if world.shrines[s].cleared { return ShrineArt.runes.count }
        guard activeShrine == s else { return 0 }
        return min(ShrineArt.runes.count, 2 * max(0, enemies.isEmpty ? wave : wave - 1))
    }

    /// How far the thorns have grown out of the ground, 0 to 1.
    private func thorns(_ s: Int) -> Float {
        guard activeShrine == s else { return 0 }
        return wave > 0 ? 1 : smoothstep(50, 34, Float(waveDelay))
    }

    /// Shrines that are in view, or close enough to throw a shadow into it.
    private func shrinesInView(_ cx: Int, _ cy: Int) -> [Int] {
        world.shrines.indices.filter { s in
            let c = world.shrines[s].center.center, r = 190
            let x = Int(c.x) - cx, y = Int(c.y) - cy
            return x > -r && x < canvas.width + r && y > -r && y < canvas.height + r
        }
    }

    /// Has to come before anything else that casts a shadow.
    func collectShrines(_ cx: Int, _ cy: Int) -> [(y: Float, what: Drawable)] {
        var list: [(y: Float, what: Drawable)] = []
        for s in shrinesInView(cx, cy) {
            let shrine = world.shrines[s], c = shrine.center.center
            if shrineWalls[s] == nil { shrineWalls[s] = ShrineArt(shrine.biome).wall(gate: shrine.gate) }
            let x = Int(c.x) - cx, y = Int(c.y) - cy
            for (k, strip) in shrineWalls[s]!.enumerated() {
                lighting.cast(strip.sprite, left: Float(x + strip.x), base: Float(y + strip.foot - 1), sky: sky)
                list.append((c.y + Float(strip.foot) - 2, .wall(s, k)))
            }
            // The wall would otherwise lie in its own shadow.
            lighting.clearRing(x, y, Shrine.wallInner, Shrine.wallOuter) { Shrine.inGap($0, gate: shrine.gate) }
            for k in 0..<50 {
                let p = Vec2(angle: Float(k) / 50 * 2 * .pi, length: Shrine.wallMiddle)
                if !Shrine.inGap(p, gate: shrine.gate) { occluders.append(Occluder(pos: c + p, radius: 7)) }
            }
            for (k, p) in ShrineArt.pillars(shrine.gate).prefix(2).enumerated() {
                list.append((c.y + p.y + ShrineArt.pillarRadius, .beacon(s, k)))
                lights.append(Light(pos: c + p + shrine.gate * 12, radius: 52, color: Self.emberLight(shrine.biome), strength: 0.9))
            }
            if thorns(s) > 0 { for k in 0..<7 { list.append((c.y + thornSpot(s, k).y, .thorn(s, k))) } }
            drawRunes(s, x, y)
        }
        return list
    }

    private func thornSpot(_ s: Int, _ k: Int) -> Vec2 {
        let gate = world.shrines[s].gate
        return gate * (Shrine.wallMiddle + (k & 1 == 0 ? 3 : -3)) + gate.perpendicular * (Float(k - 3) * 9)
    }

    func drawWall(_ s: Int, _ k: Int, _ cx: Int, _ cy: Int) {
        let c = world.shrines[s].center.center, strip = shrineWalls[s]![k]
        let foot = Int(c.y) - cy + strip.foot
        canvas.stand(at: foot)
        canvas.blit(strip.sprite, Int(c.x) - cx + strip.x, foot - strip.sprite.height)
        canvas.foot = Canvas.flat
    }

    func drawThorn(_ s: Int, _ k: Int, _ cx: Int, _ cy: Int) {
        let p = world.shrines[s].center.center + thornSpot(s, k), x = Int(p.x) - cx, y = Int(p.y) - cy
        lighting.contact(x, y, 8, 3)
        canvas.stand(at: y)
        canvas.blit(Scenery.gate, x - 8, y - 16, flip: k & 1 == 0, rise: thorns(s))
        canvas.foot = Canvas.flat
    }

    /// A light on each gate post, in the color of the ember inside.
    func drawBeacon(_ s: Int, _ k: Int, _ cx: Int, _ cy: Int) {
        let shrine = world.shrines[s], p = shrine.center.center + ShrineArt.pillars(shrine.gate)[k]
        let x = Int(p.x) - cx, foot = Int(p.y) - cy, y = foot - ShrineArt.pillarHeight(k) - 2
        let c = Self.shrineColors(shrine.biome)
        canvas.stand(at: foot + 9)
        canvas.disc(x, y, 4, Pal.ink)
        canvas.glowing {
            $0.disc(x, y, 3, c[1])
            $0.disc(x - 1, y - 1, 1, c[2])
            $0.set(x - 1, y - 1, Pal.white)
        }
        canvas.foot = Canvas.flat
    }

    private func drawRunes(_ s: Int, _ x: Int, _ y: Int) {
        let shrine = world.shrines[s], lit = runesLit(s)
        paintRunes(shrine.biome, x, y, lit: lit)
        for k in 0..<lit {
            lights.append(Light(pos: shrine.center.center + Self.runeSpot(k), radius: 26, color: Self.emberLight(shrine.biome), strength: 0.7, casts: false))
        }
    }

    private static func runeSpot(_ k: Int) -> Vec2 { Vec2(angle: (Float(k) + 0.5) * .pi / 4 - .pi / 2, length: 63.5) }

    func paintRunes(_ b: Biome, _ x: Int, _ y: Int, lit: Int) {
        let c = Self.shrineColors(b), carved = Pal.index(b == .fen ? "K" : b == .snow ? "u" : "k")
        for (k, rune) in ShrineArt.runes.enumerated() {
            let p = Self.runeSpot(k)
            let left = x + Int(p.x.rounded()) - 5, top = y + Int(p.y.rounded()) - 5, on = k < lit
            canvas.glow = on ? Pal.glowBit : 0
            for (j, row) in rune.enumerated() {
                for (i, mark) in row.enumerated() where mark == "#" { canvas.rect(left + i * 2, top + j * 2, 2, 2, on ? c[j == 2 ? 2 : 1] : carved) }
            }
            canvas.glow = 0
        }
    }
}
