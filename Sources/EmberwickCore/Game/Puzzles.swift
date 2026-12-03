/// Pushing stones onto plates.
extension Game {
    /// How long to lean against a stone before it moves, and how long it then takes.
    private static let leaning = 14, sliding = 15

    /// The stone that the player walks into, and which way.
    private func stoneAhead(_ move: Vec2) -> (site: Int, stone: Int, way: Vec2, dx: Int, dy: Int)? {
        let x = abs(move.x), y = abs(move.y)
        // A diagonal goes around it.
        guard max(x, y) > 0.4, max(x, y) > min(x, y) * 1.5 else { return nil }
        let dx = x > y ? (move.x < 0 ? -1 : 1) : 0, dy = x > y ? 0 : (move.y < 0 ? -1 : 1), way = Vec2(Float(dx), Float(dy))
        let front = Tile(player.pos + way * ((dx != 0 ? Player.half.x : Player.half.y) + 2))
        for k in world.charms.indices {
            guard let p = world.charms[k].puzzle, p.near(player.pos, 0) else { continue }
            for (j, s) in p.stones.enumerated() where world.props[s.prop].tile == front { return (k, j, way, dx, dy) }
        }
        return nil
    }

    /// How to move when there is a stone in the way, or nil if there is none. It does not slip around one as it does around a tree.
    func push(_ move: Vec2) -> Vec2? {
        guard let ahead = stoneAhead(move), let puzzle = world.charms[ahead.site].puzzle else {
            player.pushing = 0
            // Keep up with the one that is sliding, and no more.
            return slidingPace(move)
        }
        let stone = puzzle.stones[ahead.stone], t = world.props[stone.prop].tile
        guard !world.charms[ahead.site].free, stone.left == 0 else { return move * 0.5 }
        player.pushing += 1
        if player.pushing >= Self.leaning {
            player.pushing = Self.leaning / 2
            let next = Tile(t.x + ahead.dx, t.y + ahead.dy)
            if puzzle.contains(next), !world.blocksWalk(next), !enemies.contains(where: { !$0.kind.flies && $0.pos.distance(to: next.center) < 13 }) {
                slide(ahead.site, ahead.stone, to: next, over: Self.sliding)
                play(.grind)
            }
        }
        // Toward the middle of it, so that it is easy to keep going straight.
        let off = t.center - player.pos, side = ahead.dx != 0 ? Vec2(0, clamp(off.y, -0.4, 0.4)) : Vec2(clamp(off.x, -0.4, 0.4), 0)
        return ahead.way * 0.9 + side
    }

    private func slidingPace(_ move: Vec2) -> Vec2? {
        for site in world.charms {
            guard let p = site.puzzle, p.near(player.pos, 0) else { continue }
            for s in p.stones where s.left > 0 && s.time == Self.sliding {
                let to = world.props[s.prop].tile.center - player.pos, way = s.offset * -1
                if to.length < 34, way.x * move.x + way.y * move.y > 0, to.x * way.x + to.y * way.y > 0 { return move * (16 / Float(Self.sliding)) }
            }
        }
        return nil
    }

    private func slide(_ k: Int, _ j: Int, to t: Tile, over steps: Int) {
        guard let s = world.charms[k].puzzle?.stones[j] else { return }
        let from = world.props[s.prop].tile
        if world.propAt[from] == Int32(s.prop) { world.propAt[from] = -1; world.solid[from] = false }
        world.props[s.prop].tile = t
        world.propAt[t] = Int32(s.prop)
        world.solid[t] = true
        world.charms[k].puzzle?.stones[j].offset = from.center + s.slide() - t.center
        world.charms[k].puzzle?.stones[j].left = steps
        world.charms[k].puzzle?.stones[j].time = max(1, steps)
    }

    /// Whether there is a stone on a plate, and it has come to rest.
    func pressed(_ plate: Tile, _ p: StonePuzzle) -> Bool { p.stones.contains { $0.left == 0 && world.props[$0.prop].tile == plate } }

    func updatePuzzle(_ k: Int) {
        guard let p = world.charms[k].puzzle else { return }
        var moving = false
        for j in p.stones.indices where p.stones[j].left > 0 {
            world.charms[k].puzzle?.stones[j].left -= 1
            if p.stones[j].left > 1 { moving = true } else if p.plates.contains(world.props[p.stones[j].prop].tile) {
                play(.settle)
                burst(world.props[p.stones[j].prop].tile.center, "Yyl", count: 8, speed: 1.2)
            }
        }
        guard !moving, !world.charms[k].free, let now = world.charms[k].puzzle else { return }
        if now.plates.allSatisfy({ pressed($0, now) }) { return free(k) }
        // Left alone, they go back to where they were, so that nobody is stuck for good.
        if strayed(k), !now.near(player.pos, 24), !enemies.contains(where: { now.near($0.pos, 0) }) { sendHome(k) }
    }

    func strayed(_ k: Int) -> Bool { world.charms[k].puzzle?.stones.contains { world.props[$0.prop].tile != $0.home } ?? false }

    func sendHome(_ k: Int) {
        guard let p = world.charms[k].puzzle else { return }
        // All of them leave before the first arrives, since one may go where another was.
        for s in p.stones { let t = world.props[s.prop].tile; world.propAt[t] = -1; world.solid[t] = false }
        for (j, s) in p.stones.enumerated() { slide(k, j, to: s.home, over: 60) }
        // Nobody may end up inside of one.
        let front = world.charms[k].tile.center + Vec2(0, 16)
        for _ in 0..<40 where world.blocked(player.pos, half: Player.half, flying: false) && p.near(player.pos, 0) { player.pos += (front - player.pos).normalized }
        play(.grind)
    }

    /// In a puzzle that was solved long ago, the stones lie on the plates.
    func settleStones(_ k: Int) {
        guard let p = world.charms[k].puzzle else { return }
        for s in p.stones { let t = world.props[s.prop].tile; world.propAt[t] = -1; world.solid[t] = false }
        for (j, t) in p.plates.enumerated() where j < p.stones.count { slide(k, j, to: t, over: 0) }
    }
}
