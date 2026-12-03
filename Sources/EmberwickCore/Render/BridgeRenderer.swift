/// What stands on a bridge and below it. The deck itself is part of the ground.
extension PixelRenderer {
    /// Whatever has one place from back to front: a post with the rail that leads on from it, at one side of the deck.
    private struct RailPart { let x: Int, foot: Int, hasRail: Bool, inWater: Bool }

    /// `k` counts along one side, then along the other.
    private func railPart(_ b: Bridge, _ k: Int) -> RailPart {
        let posts = b.length * tileSize / BridgeArt.bay + 1, i = k % posts, far = k >= posts
        let left = b.tile.x * tileSize, top = b.tile.y * tileSize, out = i * BridgeArt.bay
        // The posts at either end stand on land.
        let wet = i > 0 && i < posts - 1
        if b.eastWest {
            return RailPart(x: left + out, foot: top + (far ? b.rows * tileSize + 1 : 2), hasRail: i < posts - 1, inWater: far && wet)
        }
        return RailPart(x: left + (far ? b.columns * tileSize + 1 : -1), foot: top + out + 2, hasRail: i < posts - 1, inWater: wet)
    }

    private func railParts(_ b: Bridge) -> Int { (b.length * tileSize / BridgeArt.bay + 1) * 2 }

    func collectBridges(_ cx: Int, _ cy: Int) -> [(y: Float, what: Drawable)] {
        var list: [(y: Float, what: Drawable)] = []
        for (n, b) in world.bridges.enumerated() {
            let left = b.tile.x * tileSize - cx, top = b.tile.y * tileSize - cy, wide = b.columns * tileSize, high = b.rows * tileSize, r = 60
            guard left < canvas.width + r, top < canvas.height + r, left + wide > -r, top + high > -r else { continue }
            shadeBridge(b, left, top, wide, high)
            for k in 0..<railParts(b) {
                let p = railPart(b, k)
                lighting.cast(BridgeArt.bridgePosts[b.land]!, left: Float(p.x - 3 - cx), base: Float(p.foot - 1 - cy), sky: sky)
                if p.hasRail && b.eastWest { lighting.cast(BridgeArt.bridgeRails[b.land]!, left: Float(p.x - cx), base: Float(p.foot - 1 - cy), sky: sky) }
                list.append((Float(p.foot), .rail(n, k)))
            }
        }
        return list
    }

    /// The dark below the deck, and the shadows of rails that run away from the viewer.
    private func shadeBridge(_ b: Bridge, _ left: Int, _ top: Int, _ wide: Int, _ high: Int) {
        // Only over the water: the first and last tile lie on the ground.
        if b.eastWest {
            let edge = top + high + BridgeArt.edgeRows
            for (k, dark) in [Float(0.75), 0.7, 0.6, 0.45, 0.25].enumerated() {
                lighting.darken(Float(left + 12 + k * 2), Float(left + wide - 12 - k * 2), rows: (edge + k)..<(edge + k + 1), dark)
            }
            return
        }
        let wet = (top + 14)..<(top + high - 14)
        for (k, dark) in [Float(0.75), 0.5, 0.25].enumerated() {
            lighting.darken(Float(left - 1 - k), Float(left), rows: wet, dark)
            lighting.darken(Float(left + wide), Float(left + wide + 1 + k), rows: wet, dark)
        }
        guard sky.shadowStrength > 0.01 else { return }
        let lift = Float(BridgeArt.railHeight - 1), lean = sky.shadow.x * lift, up = Int((sky.shadow.y * lift).rounded())
        for x in [left - 1, left + wide + 1] {
            lighting.darken(Float(x) + lean - 1.5, Float(x) + lean + 1.5, rows: (top + up)..<(top + high + up), sky.shadowStrength)
        }
    }

    func drawRail(_ n: Int, _ k: Int, _ cx: Int, _ cy: Int) {
        let b = world.bridges[n], p = railPart(b, k), x = p.x - cx, foot = p.foot - cy
        let post = BridgeArt.bridgePosts[b.land]!, pile = BridgeArt.bridgePiles[b.land]!
        defer { canvas.foot = Canvas.flat }
        canvas.stand(at: foot)
        if p.inWater {
            canvas.blit(pile, x - 3, foot - 1)
            // It is seen upside down from where the pile meets the water.
            mirror(post, x - 3, foot + pile.height - 2, cx, cy)
        }
        if p.hasRail {
            if b.eastWest {
                let rail = BridgeArt.bridgeRails[b.land]!
                canvas.blit(rail, x, foot - rail.height)
                if k >= railParts(b) / 2 { mirror(rail, x, foot + pile.height - 2, cx, cy) }
            } else {
                canvas.blit(BridgeArt.bridgeSideRails[b.land]!, x - 2, foot - BridgeArt.railHeight)
            }
        }
        canvas.blit(post, x - 3, foot - post.height)
    }
}
