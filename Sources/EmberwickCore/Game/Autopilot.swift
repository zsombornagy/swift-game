/// Plays the game through the same `Input` a person uses, and knows only as much of the island as its map shows. It powers
/// demo mode, and lets the tests prove that generated worlds can be finished, and that a stranger finds the way.
public struct Autopilot {
    private var field = Grid<Int32>(size: 0, repeating: 0)
    private var fieldGoal: Tile?
    private var fieldAge = 0
    private var retreat = 0
    private var anchor = Vec2.zero
    private var stuck = 0
    private var shove = 0
    private var shoveDir = Vec2.zero
    private var rng = RNG(seed: 99)
    /// Monsters close enough to matter, and the step at which each is noticed.
    private var watched: [(id: Int, from: Int)] = []
    /// How long that takes, in steps. A person has to spot a monster too, and then decide what to do about it.
    static let noticing = 30..<75
    /// Where money lies that it found no way to. It goes from tile to tile, and cannot squeeze past a tree as a person can.
    private var givenUp: [Vec2] = []
    /// Where it goes to see what lies beyond.
    private var edge: Tile?
    /// Until when it does not try again to reach a shrine that it has only seen from afar.
    private var noWayUntil = 0
    /// The chest it is going to, since when, and those that are not worth the way or cannot be reached.
    private var chest: (tile: Tile, since: Int)?
    private var leftAlone: [Tile] = []
    /// How many steps out of its way a chest may be.
    private static let detour = 40

    public init() {}

    public mutating func input(for g: Game) -> Input {
        // Alternate frames, so every press is a fresh press.
        let tap = g.tick % 2 == 0
        switch g.phase {
        case .title: return Input(held: g.phaseTicks > 90 && tap ? .confirm : [])
        case .dialogue:
            return Input(held: g.phaseTicks % 24 == 0 ? .interact : [])
        case .dead: return Input(held: tap ? .confirm : [])
        case .map, .paused: return Input(held: tap ? .pause : [])
        case .kingFalls, .victory: return Input()
        case .playing: break
        }
        return mind(g, spin(g) ?? fight(g) ?? travel(g))
    }

    /// The same, but rolls through rings of ice, and puts out embers or walks around them, most of the time.
    private func mind(_ g: Game, _ input: Input) -> Input {
        let p = g.player
        for h in g.hazards where h.hurts {
            switch h.kind {
            case .frost:
                let gap = p.pos.distance(to: h.pos) - h.radius
                if gap > 0, gap < 11, p.rollCooldown == 0, p.roll == 0, p.invulnerable == 0, g.tick / 60 % 4 != 0 {
                    return Input(move: (h.pos - p.pos).normalized.perpendicular, held: g.tick % 2 == 0 ? input.held.union(.roll) : input.held.subtracting(.roll))
                }
            case .embers, .thorns:
                let to = h.pos - p.pos, ahead = to.x * input.move.x + to.y * input.move.y
                guard to.length < h.radius + 9, ahead > 0 || to.length < h.radius, p.roll == 0, g.tick / 60 % 3 != 0 else { continue }
                if p.charge == 0, p.drinking == 0, p.swing == 0 { return Input(move: to.normalized, held: g.tick % 2 == 0 ? .attack : []) }
                let side = to.normalized.perpendicular, sign: Float = side.x * input.move.x + side.y * input.move.y < 0 ? -1 : 1
                return Input(move: to.normalized * -0.8 + side * sign, held: input.held)
            }
        }
        return input
    }

    // MARK: - Combat

    /// The monsters within `range` that it has noticed. It loses sight of them only a good deal further away.
    private mutating func notice(_ g: Game, within range: Float) -> [Enemy] {
        let p = g.player
        watched.removeAll { w in !g.enemies.contains { $0.id == w.id && $0.body.distance(to: p.body) < range + 80 } }
        let near = g.enemies.filter { $0.state != .spawning && $0.body.distance(to: p.body) < range }
        for e in near where !watched.contains(where: { $0.id == e.id }) { watched.append((e.id, g.tick + rng.int(Self.noticing))) }
        // Nobody overlooks what has just hit them.
        if p.hurtFlash > 0 { for k in watched.indices { watched[k].from = min(watched[k].from, g.tick) } }
        return near.filter { e in watched.contains { $0.id == e.id && $0.from <= g.tick } }
    }

    /// Surrounded in a shrine or by guards, it holds the sword back, keeps away from the nearest until the light is gathered, and then goes in.
    private mutating func spin(_ g: Game) -> Input? {
        let p = g.player
        guard g.activeShrine != nil || g.activeSite != nil, p.roll == 0, p.drinking == 0 else { return nil }
        let live = g.enemies.filter { $0.state != .spawning && $0.body.distance(to: p.body) < 110 }
        guard live.count >= 3 || p.charge > 0 && !live.isEmpty, p.charge > 0 || p.swing > 0,
              let near = live.min(by: { $0.body.distance(to: p.body) < $1.body.distance(to: p.body) }) else { return nil }
        // Anything about to connect comes first.
        if p.rollCooldown == 0, g.projectiles.contains(where: { !$0.friendly && $0.pos.distance(to: p.body) < 30 }) { return nil }
        let to = near.body - p.body
        // Too close to begin.
        if p.charge == 0, to.length < 34 { return nil }
        if p.charged { return Input(move: to.normalized, held: to.length < Game.swordReach + 4 + near.radius ? [] : .attack) }
        let away = to.normalized * -1 + to.normalized.perpendicular * 0.6
        return Input(move: to.length < 70 ? away : .zero, held: .attack)
    }

    private mutating func fight(_ g: Game) -> Input? {
        let p = g.player
        let range: Float = g.activeShrine != nil || g.activeSite != nil || g.bossActive ? 500 : 80
        let live = notice(g, within: range)
        let ready = p.rollCooldown == 0 && p.invulnerable == 0
        if p.drinking == 0, p.potions > 0, p.hp <= min(5, p.maxHP / 2 + 1), !g.enemies.contains(where: { $0.body.distance(to: p.body) < 55 }) {
            return Input(held: g.tick % 2 == 0 ? .drink : [])
        }
        // Now and then it knocks a bolt back. A person does not manage that every time either.
        if p.swing == 0, p.roll == 0, p.drinking == 0, g.tick / 40 % 2 == 0,
           let s = g.projectiles.first(where: { !$0.friendly && $0.pos.distance(to: p.body) < p.swingReach + 4 && ($0.pos - p.body).normalized.distance(to: $0.vel.normalized * -1) < 0.5 }) {
            return Input(move: (s.pos - p.body).normalized, held: g.tick % 2 == 0 ? .attack : [])
        }
        // Roll across the path of anything about to connect.
        if ready {
            for s in g.projectiles where !s.friendly {
                let to = p.body - s.pos
                let closing = (to.x * s.vel.x + to.y * s.vel.y) / max(0.1, s.vel.length)
                let miss = abs(to.x * s.vel.y - to.y * s.vel.x) / max(0.1, s.vel.length)
                if closing > 0 && closing < 24 && miss < 9 { return dodge(g, s.vel) }
            }
            for e in live where e.state == .acting && (e.kind == .golem || e.kind == .bat || (e.kind == .king && e.move == 1)) {
                let to = p.body - e.body
                if to.length < (e.kind == .bat ? 26 : 48), to.x * e.vel.x + to.y * e.vel.y > 0 { return dodge(g, e.vel) }
            }
        }
        guard let e = live.min(by: { $0.body.distance(to: p.body) < $1.body.distance(to: p.body) }) else { return nil }
        // Out of reach across water or walls: leave it alone while travelling.
        let to = e.body - p.body
        if retreat > 0 {
            retreat -= 1
            let away = to.normalized * -1 + to.normalized.perpendicular * 0.5
            return Input(move: to.length < 60 ? away : .zero)
        }
        if to.length < p.swingReach + e.radius - 4 {
            if p.swing <= 3 {
                if rng.chance(0.4) { retreat = 14 }
                return Input(move: to.normalized, held: g.tick % 2 == 0 ? .attack : [])
            }
            return Input(move: to.normalized * -0.6)
        }
        if range < 100 {
            guard clear(g, p.pos, e.pos) else { return nil }
            return Input(move: to.normalized)
        }
        if clear(g, p.pos, e.pos) { return Input(move: to.normalized) }
        return follow(g, Tile(e.pos), refresh: 12)
    }

    private func dodge(_ g: Game, _ v: Vec2) -> Input {
        var side = v.normalized.perpendicular
        let here = g.player.pos
        if g.world.blocked(here + side * 24, half: Player.half, flying: false) { side *= -1 }
        return Input(move: side, held: g.tick % 2 == 0 ? .roll : [])
    }

    private func clear(_ g: Game, _ a: Vec2, _ b: Vec2) -> Bool {
        // Fine enough that no corner fits in between, or it would walk into one for good.
        let n = max(1, Int(a.distance(to: b) / 2))
        for k in 0...n where g.world.blocked(a + (b - a) * (Float(k) / Float(n)), half: Player.half, flying: false) { return false }
        return true
    }

    // MARK: - Errands

    private mutating func travel(_ g: Game) -> Input {
        retreat = 0
        let p = g.player
        if let ember = g.pickups.first(where: { $0.isEmber }) { return follow(g, Tile(ember.pos), refresh: 60, finish: ember.pos) }
        if g.activeShrine == nil, g.activeSite == nil, let near = g.pickups.filter({ $0.pos.distance(to: p.pos) < 70 && clear(g, p.pos, $0.pos) })
            .min(by: { $0.pos.distance(to: p.pos) < $1.pos.distance(to: p.pos) }) {
            return Input(move: (near.pos - p.pos).normalized)
        }
        if g.activeShrine != nil || g.activeSite != nil || g.bossActive { return Input() }

        if let purse = g.pickups.first(where: { $0.lasts && !givenUp.contains($0.pos) }) {
            let way = follow(g, Tile(purse.pos), refresh: 60, finish: purse.pos), here = Tile(p.pos)
            if ([here] + here.neighbors).allSatisfy({ !field.contains($0) || field[$0] < 0 }) { givenUp.append(purse.pos) }
            return way
        }
        // Potions come after the sword.
        if p.potions == 0, p.damage > 1, p.coins >= g.potionPrice * 3, 
           let trader = g.npcs.filter({ $0.role == .trader && g.explored[Tile($0.pos)] }).min(by: { $0.pos.distance(to: p.pos) < $1.pos.distance(to: p.pos) }) {
            return visit(g, trader.pos)
        }

        if let way = open(g) { return way }

        // Say hello to everyone, spend money when at home, and go there for the sword before it is lost.
        let home = Tile(p.pos).distance(to: g.world.village) < 12
        if home || p.embers.count == 3 || p.damage == 1 && p.coins >= g.whetstonePrice {
            for n in g.npcs {
                let wants = switch n.role {
                case .elder: n.talks == 0
                case .smith: n.talks == 0 || p.damage == 1 && p.coins >= g.whetstonePrice
                case .baker: n.talks == 0 || p.damage > 1 && p.cakes < Game.cakeLimit && p.coins >= g.cakePrice
                case .child: n.talks == 0
                case .trader: false
                }
                if wants { return visit(g, n.pos) }
            }
        }
        if g.world.shrines.allSatisfy({ $0.cleared }) { return visit(g, g.world.village.center) }
        let seen = g.world.shrines.filter { !$0.cleared && g.found($0) }
        if g.tick >= noWayUntil, let next = seen.min(by: { $0.center.distance(to: Tile(p.pos)) < $1.center.distance(to: Tile(p.pos)) }) {
            let way = follow(g, next.center, refresh: 120)
            // Seen across water, perhaps, and the way there is not known yet.
            if field[Tile(p.pos)] >= 0 { return way }
            noWayUntil = g.tick + 300
        }
        return explore(g)
    }

    // MARK: - Finding the way

    /// Goes where a path leaves the land it knows, and without one to the nearest place from which there is more to see.
    private mutating func explore(_ g: Game) -> Input {
        if shove > 0 { shove -= 1; return Input(move: shoveDir) }
        if edge.map({ !leadsOn(g, $0) }) ?? true { edge = nearestEdge(g) }
        guard let edge else {
            // It squeezed in between some trees, and from tile to tile there is no way out.
            push()
            return Input(move: shoveDir)
        }
        let way = follow(g, edge, refresh: 120)
        // It may have been washed up somewhere else in the meantime.
        if field[Tile(g.player.pos)] < 0 { self.edge = nil }
        return way
    }

    private func leadsOn(_ g: Game, _ t: Tile) -> Bool { t.neighbors.contains { g.explored.contains($0) && !g.explored[$0] } }

    private func nearestEdge(_ g: Game) -> Tile? {
        var seen = Grid(size: g.world.size, repeating: false), queue = [Tile(g.player.pos)], head = 0, other: Tile?
        guard seen.contains(queue[0]) else { return nil }
        seen[queue[0]] = true
        while head < queue.count {
            let t = queue[head]
            head += 1
            if leadsOn(g, t) {
                let ground = g.world.ground[t]
                // At the end of a path, the gate of a shrine is in view before the shrine is.
                if ground == .path || ground == .plank || ground == .stone { return t }
                if other == nil { other = t }
            }
            for q in t.neighbors where seen.contains(q) && !seen[q] && g.explored[q] && !g.world.blocksWalk(q) {
                seen[q] = true
                queue.append(q)
            }
        }
        return other
    }

    /// Opens chests that come into view, if they are not far out of its way. Those with a charm are a matter of their own.
    private mutating func open(_ g: Game) -> Input? {
        let here = Tile(g.player.pos)
        if chest == nil, g.tick % 16 == 0 {
            // Not more than the smallest window shows.
            let wide = Game.width / 2 / tileSize, high = Game.height / 2 / tileSize, middle = Tile(g.camera)
            for y in (middle.y - high)...(middle.y + high) {
                for x in (middle.x - wide)...(middle.x + wide) {
                    let t = Tile(x, y)
                    guard let id = g.world.prop(t), g.world.props[id].kind == .chest, g.world.props[id].variant == 0, g.world.props[id].active,
                          !leftAlone.contains(t), t.distance(to: here) < (chest?.tile.distance(to: here) ?? .infinity) else { continue }
                    chest = (t, g.tick)
                }
            }
        }
        guard let c = chest else { return nil }
        guard let id = g.world.prop(c.tile), g.world.props[id].active else { chest = nil; return nil }
        let way = visit(g, c.tile.center), steps = field[here]
        if steps < 0 || steps > Self.detour || g.tick - c.since > 60 * 30 {
            leftAlone.append(c.tile)
            chest = nil
            return nil
        }
        return way
    }

    private mutating func visit(_ g: Game, _ target: Vec2) -> Input {
        var i = follow(g, Tile(target), refresh: 60, finish: target)
        if g.interactTarget != nil && g.player.pos.distance(to: target) < 22 && g.tick % 2 == 0 { i.held = .interact }
        return i
    }

    /// Anywhere, for a moment.
    private mutating func push() {
        shove = 24
        shoveDir = Vec2(angle: rng.range(0, 2 * .pi))
    }

    /// Walks downhill on a breadth-first distance field centred on the goal, over land that it has seen.
    private mutating func follow(_ g: Game, _ goal: Tile, refresh: Int, finish: Vec2? = nil) -> Input {
        fieldAge += 1
        if fieldGoal != goal || fieldAge > refresh || field.size == 0 {
            field = g.world.distances(from: goal, within: g.explored)
            fieldGoal = goal
            fieldAge = 0
        }
        let p = g.player.pos
        if shove > 0 { shove -= 1; return Input(move: shoveDir) }
        // Jittering against a villager still moves a little, so measure
        // progress from an anchor instead of from the previous frame.
        if p.distance(to: anchor) > 10 { anchor = p; stuck = 0 } else { stuck += 1 }
        if stuck > 60 {
            stuck = 0
            push()
        }
        let here = Tile(p)
        if here == goal, let finish { return Input(move: (finish - p).normalized) }
        var best = here, bestD = Int32.max
        for t in [here] + here.neighbors {
            guard field.contains(t) else { continue }
            let d = field[t]
            if d >= 0 && d < bestD { bestD = d; best = t }
        }
        let d = best.center - p
        return Input(move: d.length < 1 ? .zero : d.normalized)
    }
}
