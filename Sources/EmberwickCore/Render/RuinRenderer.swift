/// The floor of a ruin, and the thorns around a chest with a charm.
extension PixelRenderer {
    func drawRuins(_ cx: Int, _ cy: Int) {
        for site in world.charms {
            guard let p = site.puzzle else { continue }
            let x0 = p.corner.x * 16 - cx, y0 = p.corner.y * 16 - cy
            guard x0 < canvas.width, y0 < canvas.height, x0 + StonePuzzle.columns * 16 > 0, y0 + StonePuzzle.rows * 16 + 16 > 0 else { continue }
            let noise = Noise(seed: 909)
            // One more row is where the way in is.
            for y in 0...StonePuzzle.rows {
                for x in 0..<StonePuzzle.columns where y < StonePuzzle.rows || StonePuzzle.door.contains(x) {
                    let t = Tile(p.corner.x + x, p.corner.y + y), h = Int(noise.hash(t.x, t.y) & 0xffffff)
                    // Grass has taken some of them.
                    if !p.plates.contains(t), h % 11 == 0 { continue }
                    canvas.blit(RuinArt.ruinFloor[h / 16 % RuinArt.ruinFloor.count], x0 + x * 16, y0 + y * 16)
                }
            }
            for t in p.plates {
                let lit = game.pressed(t, p)
                canvas.blit(RuinArt.ruinPlates[lit ? 1 : 0], t.x * 16 - cx, t.y * 16 - cy)
                lights.append(Light(pos: t.center + Vec2(0, 10), radius: lit ? 44 : 20, color: Light.lantern, strength: lit ? 1.1 : 0.45, casts: false))
            }
        }
    }

    func collectChestThorns(_ cx: Int, _ cy: Int) -> [(y: Float, what: Drawable)] {
        var list: [(y: Float, what: Drawable)] = []
        for (k, site) in world.charms.enumerated() where site.thorns > 0 {
            let c = site.tile.center, x = Int(c.x) - cx, y = Int(c.y) - cy
            guard x > -40, y > -40, x < canvas.width + 40, y < canvas.height + 40 else { continue }
            for (j, p) in Self.thornsOfChest.enumerated() { list.append((c.y + p.at.y, .chestThorn(k, j))) }
        }
        return list
    }

    func drawChestThorn(_ k: Int, _ j: Int, _ cx: Int, _ cy: Int) {
        let thorn = Self.thornsOfChest[j], p = world.charms[k].tile.center + thorn.at
        drawBriar(Int(p.x) - cx, Int(p.y) - cy, flip: j & 1 == 0, grown: world.charms[k].thorns * thorn.high)
    }
}
