/// What moves, burns or glows: put together anew for every frame.
extension LowPolyRenderer {
    private func at(_ p: V3) -> Pose { Pose().moved(p.x, p.y, p.z) }

    // MARK: - Props

    func flame(_ p: V3, _ size: Float, seed: Int) {
        sparks.glow = 1
        for (k, c) in Paint.ramp("oOyY").enumerated() {
            let t = now * 0.16 + Float(seed % 50) + Float(k) * 0.8, w = sin(t) * Float(k) * 0.45 * size, high = 1 + 0.12 * sin(t * 1.7)
            let r = (3.3 - Float(k) * 0.72) * size
            // Each is a little nearer to the viewer than the one around it, or only the outermost would be seen.
            let o = p + Self.back * (Float(k) * 1.5 * size), y = o.y - Float(k) * 0.7 * size
            sparks.post(o.x + w * 0.4, o.z, from: y - 1.5 * size, to: y + r * 0.5, r * 0.5, r, sides: 9, c, spin: t * 0.3)
            sparks.post(o.x + w * 0.4, o.z, from: y + r * 0.5, to: y + r * 3.2 * high, r, 0.05, sides: 9, c, spin: t * 0.3)
        }
        // One spark after the other.
        let age = (now * 0.02 + Float(seed % 17) * 0.13).truncatingRemainder(dividingBy: 1), s = 0.55 * size * (1 - age)
        sparks.block(V3(p.x + sin(now * 0.05 + Float(seed)) * 2.5 * size, p.y + (6 + age * 16) * size, p.z), V3(s, s, s), Paint("y"))
        sparks.glow = 0
    }

    /// Puffs that rise, swell and shrink away. Their places depend only on the time.
    func smoke(_ from: V3, seed: Int, size: Float) {
        for k in 0..<6 {
            let raw = now * 0.0035 + Float(k) / 6 + Float(seed % 17) / 17, age = raw - raw.rounded(.down)
            let r = (2.4 + age * 6) * min(1, age * 7) * (1 - age * age) * size
            guard r > 0.2 else { continue }
            let pale = RGB(0.55, 0.58, 0.64) * (0.25 + 0.75 * ambient.g)
            halo(from + V3(age * age * 24 + sin(age * 7 + Float(k)) * 2, age * 34, 0) * size, r * 1.9, pale, 0.42 * (1 - age))
        }
    }

    func addLively(_ id: Int) {
        let p = world.props[id], f = foot(p), shake = flicker(id)
        switch p.kind {
        case .lamp:
            let level = lampLevel(p)
            guard level > 0 else { return }
            shine(f + V3(0, 20, 6), 88 * shake, Light.fire, 1.6 * level * shake)
            flame(f + V3(0, 24, 0), 0.95 * smoothstep(0.1, 0.9, level), seed: id)
            halo(f + V3(0, 27, 0), 20, Light.fire, 0.30 * level * shake)
        case .torch:
            guard torchLit(p) else { return }
            shine(f + V3(0, 15, 5), 80 * shake, Light.fire, 1.3 * shake)
            flame(f + V3(0, 11, 0), 1.3, seed: id)
            halo(f + V3(0, 16, 0), 22, Light.fire, 0.28 * shake)
        case .ember:
            let colors: [RGB] = [RGB(1, 0.84, 0.42), Light.fire, Light.moss, Light.ice]
            let pulse = 1 + sin(now * 0.02 + Float(p.look % 63)) * 0.15
            shine(f + V3(0, 9, 5), 52, colors[p.biome.rawValue], 1.0 * pulse)
            halo(f + V3(0, 6, 0), 15, colors[p.biome.rawValue], 0.16 * pulse)
            if p.biome == .autumn { smoke(f + V3(0, 6, 0), seed: id, size: 0.5) }
        case .house:
            let door = V3(Float(p.tile.x * 16 + 32), 0, Float(p.tile.y * 16 + 32))
            if ambient.g < 0.93 {
                for l in Scenery.houses[p.variant].lights { shine(door + V3(Float(l.x - 36), 12, 10), 56 * shake, l.color, 1.1 * shake) }
            }
            if let c = Mesh.chimney(p.house) { smoke(door + c, seed: id, size: 1) }
        case .greatLantern:
            let fire = f + V3(0, 39, -1)
            if lanternLit {
                shine(f + V3(0, 46, 14), 260 * shake, Light.lantern, 2.3 * shake)
                flame(fire, 1.7, seed: 1)
                halo(fire + V3(0, 5, 0), 60, Light.lantern, 0.4 * shake)
            } else {
                let n = phase == .title ? 3 : player.embers.count
                guard n > 0 else { return }
                shine(f + V3(0, 40, 14), (55 + Float(n) * 20) * shake, Light.fire, 1.4 * shake)
                flame(fire, 1, seed: 1)
                halo(fire + V3(0, 4, 0), 26, Light.fire, 0.3 * shake)
            }
        case .pedestal:
            guard let s = world.shrines.first(where: { $0.center == p.tile }), !s.cleared else { return }
            let color = Self.emberLight(p.biome), e = f + V3(0, 26 + sin(now * 0.05) * 2, 0)
            ember(e, p.biome, 1.1)
            shine(f + V3(0, 24, 10), 72 * shake, color, 1.5 * shake)
        case .chest:
            if lids[id] == nil { lids[id] = p.active ? 0 : 1 }
            if !p.active, lids[id] == 0 { lids[id] = 0.01 }
            let open = p.active ? 0 : lids[id]!
            if p.active { lids[id] = 0 }
            things.pose = at(f)
            things.chest(open: smoothstep(0, 1, open))
            if p.active { glint(f + V3(3, 9, 5), seed: id) }
        case .floating:
            let drift = Float(p.look % 63)
            let x = f.x + sin(now * 0.012 + drift) * 1.6, z = f.z - 4 + sin(now * 0.019 + drift * 2) * 0.9
            guard relief.depth(x, z) > 0.75 else { return }
            things.pose = at(V3(x, GroundBuilder.waterLevel + sin(now * 0.03 + drift) * 0.5 + 0.6, z))
            things.floating(p)
        // These never change, so `stand` is all there is to them.
        case .tree, .rock, .bush, .stump, .tallGrass, .flower, .litter, .reeds, .clutter, .ruin, .sign, .wall, .gate, .masonry, .boulder: break
        }
        things.pose = Pose()
    }

    /// A star that swells and shrinks, to say that there is something in it.
    private func glint(_ p: V3, seed: Int) {
        let t = (now / 110 + Float(seed % 13) / 13).truncatingRemainder(dividingBy: 1), s = sin(min(1, t * 4) * .pi) * 2.6
        guard s > 0.1 else { return }
        sparks.glow = 1
        for (a, b) in [(Self.right, Self.up), (Self.up, Self.right)] {
            sparks.triangle(p - b * 0.35, p + b * 0.35, p + a * s, Paint("W"))
            sparks.triangle(p - b * 0.35, p + b * 0.35, p - a * s, Paint("W"))
        }
        sparks.glow = 0
    }

    /// Anyone's goal: a drop of living fire.
    func ember(_ p: V3, _ b: Biome, _ k: Float) {
        let c = Paint.ramp(b == .fen ? "GwHl" : b == .snow ? "UcCi" : "oOyY"), turn = now * 0.03
        sparks.glow = 1
        for (j, r) in [Float(4.4), 3].enumerated() {
            let paint = c[j == 0 ? 1 : 3], z = p.z + Float(j) * 2.2
            sparks.post(p.x, z, from: p.y - r * k, to: p.y, 0.1, r * k, sides: 10, j == 0 ? c[1] : c[2], spin: turn)
            sparks.post(p.x, z, from: p.y, to: p.y + r * 2.1 * k, r * k, 0.05, sides: 10, paint, spin: turn)
        }
        sparks.glow = 0
        halo(p, 24 * k, Self.emberLight(b), 0.38)
    }

    /// The stones and the plates of a ruin, and what holds the chest shut.
    func addCharmSite(_ site: CharmSite) {
        if let p = site.puzzle {
            for s in p.stones {
                let prop = world.props[s.prop], off = s.slide(blend), f = foot(prop)
                things.pose = at(f + V3(off.x, 0, off.y))
                things.boulder(lit: settled(prop) ? 1 : 0)
            }
            for t in p.plates {
                let lit: Float = game.pressed(t, p) ? 1 : 0, c = V3(t.center.x, 0, t.center.y)
                sparks.pose = at(c)
                sparks.plateSign(lit: lit)
                shine(c + V3(0, 10, 12), 26 + lit * 24, Light.lantern, 0.5 + lit * 0.7)
            }
            sparks.pose = Pose()
        }
        if site.thorns > 0 {
            for (j, p) in Self.thornsOfChest.enumerated() {
                things.pose = at(spot(site.tile.center + p.at)).turned(Float(j) * 2).scaled(0.75)
                things.thorn(site.thorns * p.high, j)
            }
        }
        things.pose = Pose()
    }

    func addShrine(_ k: Int) {
        let s = world.shrines[k], c = s.center.center, color = Self.emberLight(s.biome), paint = Self.shrineColors(s.biome)
        let lit = runesLit(k)
        sparks.pose = at(V3(c.x, 0, c.y))
        sparks.runes(s.biome, lit: lit)
        sparks.pose = Pose()
        for j in 0..<lit {
            let p = c + Self.runeSpot(j)
            shine(V3(p.x, 8, p.y), 28, color, 0.7)
        }
        for (j, p) in ShrineArt.pillars(s.gate).prefix(2).enumerated() {
            let b = V3(c.x + p.x, Float(ShrineArt.pillarHeight(j)) + 4.2, c.y + p.y)
            sparks.glow = 1
            sparks.blob(b, 4, [Paint(index: paint[1]), Paint(index: paint[2])], seed: 1, lumps: 0.03)
            sparks.glow = 0
            halo(b, 17, color, 0.26)
            shine(b + V3(s.gate.x * 12, -6, s.gate.y * 12), 62, color, 1.0)
        }
        let grown = thorns(k)
        guard grown > 0 else { return }
        for j in 0..<7 {
            let p = c + thornSpot(k, j)
            things.pose = at(V3(p.x, 0, p.y))
            things.thorn(grown, j)
        }
        things.pose = Pose()
    }

    // MARK: - People and monsters

    func addFigures() {
        figures.outline = 1
        figures.material = .figure
        if !bossActive {
            for n in npcs where n.pos.distance(to: lanternPos) < dawnReach && near(n.pos) {
                let p = spot(n.pos), to = player.pos - n.pos, close = playerVisible && to.length < 70
                figures.pose = at(p)
                // They turn their heads, as far as a neck allows.
                let look = close ? clamp(Self.yaw(to), -1.1, 1.1) : Float(gaze(n)) * 0.6
                figures.villager(n, look: ease(n, look), tick: now, blink: (tick + n.role.rawValue * 71) % 230 < 7)
            }
        }
        for e in enemies { addEnemy(e) }
        figures.tint = nil
        if phase == .kingFalls && phaseTicks < Game.sunBursts {
            figures.pose = at(spot(fallenKing.pos, fallenHeight + 4))
            figures.king(tick: now, rage: 1, burning: Float(phaseTicks) / Float(Game.sunBursts), power: fallenKing.power)
        }
        if playerVisible { addPlayer() }
        figures.pose = Pose()
    }

    /// Within reach of the largest view.
    func near(_ p: Vec2) -> Bool { abs(p.x - focus.x) < 620 && abs(p.y - focus.z) < 560 }

    /// Villagers have no state here, so their heads follow the same way monsters turn.
    private func ease(_ n: NPC, _ look: Float) -> Float {
        let id = -1 - n.role.rawValue - n.land.rawValue * 8
        var w = walkers[id] ?? Walker(from: n.pos, to: n.pos, fromZ: 0, toZ: 0, yaw: look, fromYaw: look, walk: now, seen: .max)
        w.yaw += (look - w.yaw) * (1 - pow(0.88, clamp(now - w.walk, 0, 5)))
        w.walk = now
        walkers[id] = w
        return w.yaw
    }

    private func addEnemy(_ e: Enemy) {
        guard near(e.pos) else { return }
        let w = walkers[e.id] ?? Walker(from: e.pos, to: e.pos, fromZ: e.z, toZ: e.z, yaw: 0, fromYaw: 0, walk: 0, seen: 0)
        let pos = w.from + (w.to - w.from) * blend, z = lerp(w.fromZ, w.toZ, blend), yaw = w.fromYaw + angleDelta(w.yaw, w.fromYaw) * blend
        let age = Float(e.age) - 1 + blend
        // The view reaches further north than the pixel art does. Nobody just appears there, or vanishes.
        let size = min(smoothstep(0, 25, age), 1 - smoothstep(385, 418, e.pos.distance(to: player.pos)))
        guard e.kind == .king || e.state == .spawning || size > 0.01 else { return }
        var pose = at(spot(pos, z)).turned(yaw)
        let small = e.kind != .king && e.state != .spawning && e.shrine == nil
        if small { pose = pose.scaled(size) }
        // Or a dot would be left of the smallest.
        figures.outline = small ? size : 1
        defer { figures.outline = 1 }
        // How far it has to rise out of the ground, and for how many steps it winds up.
        let (tall, windup): (Float, Float) = switch e.kind {
        case .slime: (12, 0)
        case .bat: (14, 18)
        case .husk: (20, 26)
        case .golem: (22, 30)
        case .king: (46, 40)
        }
        let wound = e.state == .windup && windup > 0 ? smoothstep(0, 0.7, 1 - Float(e.timer) / (windup * game.difficulty.pace)) : 0
        figures.tint = nil
        var rise: Float = 1
        if e.state == .spawning { rise = 1 - (Float(e.timer) - blend + 1) / 45; figures.tint = (Paint("v"), 1 - smoothstep(0.7, 1, rise) * 0.6) }
        if e.kind == .king && bossIntro > 0 { rise = 1 - Float(bossIntro) / 150 }
        if e.frozen > 0 { figures.tint = (Paint("C"), 0.7) }
        if e.flash > 3 { figures.tint = (Paint("W"), 0.9) }
        pose = pose.moved(0, (clamp(rise, 0, 1) - 1) * tall, 0)
        figures.pose = pose
        switch e.kind {
        case .slime:
            let t = 1 - (Float(e.timer) - blend) / 26
            let stretch = e.state == .acting ? 1 + sin(t * 2 * .pi + 0.6) * 0.18 : 1 + sin(age * 0.14) * 0.06 - smoothstep(9, 0, Float(e.timer)) * 0.22
            if e.big { figures.pose = pose.scaled(1.5) }
            figures.slime(e.biome, stretch: stretch, twins: e.big)
        case .bat: figures.bat(flap: sin(age * 0.5) * 0.9 + 0.1, dive: e.state == .acting)
        case .husk:
            figures.husk(walk: w.walk, casting: wound)
            shine(spot(pos + Vec2(0, 5), 14), lerp(34, 60, wound), wound > 0.4 ? Light.fire : Light.violet, 1 + wound * 0.4)
        case .golem:
            figures.pose = pose.moved(sin(age * 1.4) * 0.6 * wound, 0, 0)
            let slams = e.move == 1, time = Float(e.timer) - blend
            let raised = !slams ? 0 : e.state == .windup ? smoothstep(0, 0.6, 1 - time / (Float(Game.slamWindup) * game.difficulty.pace))
                : e.state == .recovering ? 1 - smoothstep(0, 6, Float(Game.slamRest) - time) : 0
            figures.golem(walk: w.walk * 0.8, coiled: slams ? 0 : e.state == .acting ? 0.8 : wound, dazed: e.state == .recovering, raised: raised)
            guard e.state == .recovering else { break }
            sparks.glow = 1
            for k in 0..<3 {
                let a = now * 0.1 + Float(k) * 2.1
                sparks.block(spot(pos, 25) + V3(cos(a) * 9, sin(a * 2) * 1, sin(a) * 9), V3(1, 1, 1), Paint("y"))
            }
            sparks.glow = 0
        case .king:
            figures.pose = pose.moved(sin(age * 1.4) * 0.8 * wound, 4, 0)
            let turned = Float(e.powerAge) - 1 + blend
            figures.king(tick: now, rage: e.move == 3 && e.state == .acting ? 1 - smoothstep(12, 0, Float(e.timer)) : wound, power: e.power, before: e.powerBefore, turned: smoothstep(0, 40, turned))
            shine(spot(pos, 20) + V3(0, 0, 14), 100, Light.king(e.power, after: e.powerBefore, age: turned), 1.5 * clamp(rise, 0, 1))
        }
    }

    private func addPlayer() {
        let p = player, pos = previousPlayerPos + (p.pos - previousPlayerPos) * blend
        let foot = spot(pos), yaw = playerYaw.from + angleDelta(playerYaw.to, playerYaw.from) * blend
        let outfit = Mesh.Outfit(robe: (Paint("c"), Paint("U")), scarf: Paint("O"), hair: Paint("c"), hood: Paint("c"), pack: Paint("B"))
        if p.hurtFlash > 0 { figures.tint = (Paint("W"), Float(p.hurtFlash) / 8 * 0.8) }
        defer { figures.tint = nil }
        shine(foot + V3(0, 15, 5), p.lightRadius * 1.3 + sin(now * 0.03) * 1.5 + sin(now * 0.23) * 0.5, Light.lantern, 1.6)

        var s = Mesh.Stance()
        s.step = p.moving ? (p.walk + (blend - 1) * 0.12) * .pi / 2 * 1.35 : 0
        s.blink = tick % 260 < 6
        var body = at(foot).turned(yaw)
        if let b = p.holding {
            body = at(foot)
            s.arms = (2.9, 2.9)
            s.nod = -0.2
            let e = foot + V3(0, 29 + sin(now * 0.07) * 1.5, 1)
            ember(e, b, 1)
            shine(e + V3(0, 0, 8), 105, Self.emberLight(b), 1.6)
        } else if p.drinking > 0 {
            s.arms = (0.2, 2.5)
            s.nod = -0.5
            let hand = body.moved(1.6, 18.5, 5.4).pitched(2.1)
            things.pose = hand
            let full = Float(p.drinking) / Float(Player.drinkFrames)
            things.blob(V3(0, 0, 0), V3(2.3, 2.5, 2.3), [Paint(full > 0.35 ? "R" : "X"), Paint(full > 0.7 ? "P" : "X")], seed: 1, lumps: 0)
            things.post(0, 0, from: 2, to: 4.2, 0.9, 0.9, sides: 8, Paint("S"))
            things.pose = Pose()
        } else if p.roll > 0 {
            let t = 1 - (Float(p.roll) - blend) / Float(Player.rollFrames)
            body = body.moved(0, 7 + sin(t * .pi) * 3, 0).pitched(t * 2 * .pi).moved(0, -8, 0).scaled(1, 0.9, 1)
            s.arms = (1.6, 1.6)
            s.nod = 0.7
        }
        let ready = p.roll == 0 && p.holding == nil && p.drinking == 0, swinging = p.swing > 0 && ready, gathering = p.charge > 0 && ready && !swinging
        if swinging {
            s.arms = (0.4, 1.55)
            // The body turns into the blow.
            let t = swingTime
            let turn = p.spinning ? smoothstep(0, 0.8, t) * (0.9 + 2 * .pi) : smoothstep(0, 0.65, t) * 0.9
            body = at(foot).turned(yaw - p.swingSide * (turn - 0.45))
        } else if gathering {
            s.arms = (0.4, 1.55)
            body = at(foot).turned(yaw - p.swingSide * 0.45)
        }
        figures.pose = body
        figures.person(outfit, s)
        // The end of the scarf trails behind.
        let wave = sin(now * 0.12) * 0.7, blow: Float = p.moving ? 3 : 0
        figures.piece(V3(-0.8, 11.8, -2.8), V3(wave, -5.4 + blow, -3.4 - blow * 1.3), V3(1.2, 0, 0), V3(0, 0.6, -0.8).unit, Paint("o"), Paint("O"))
        figures.piece(V3(1.3, 11.6, -2.8), V3(0.6 - wave, -4 + blow * 0.8, -2.8 - blow), V3(1, 0, 0), V3(0, 0.6, -0.8).unit, Paint("O"), Paint("y").mixed(Paint("O"), 0.5))
        // The lantern swings from the belt.
        let hung = body.moved(-4.9, 6, 1.4).pitched(sin(s.step) * 0.35)
        figures.pose = hung
        figures.box(V3(-1.3, -4, -1.3), V3(1.3, -3.4, 1.3), Paint("N"))
        figures.box(V3(-1.3, -0.8, -1.3), V3(1.3, 0, 1.3), Paint("N"))
        figures.glow = 1
        figures.box(V3(-1, -3.4, -1), V3(1, -0.8, 1), Paint("y"))
        figures.glow = 0
        halo(hung(V3(0, -2, 0)), 11, Light.lantern, 0.22 * (1.15 - min(1, ambient.g) * 0.75))
        if swinging { swing(foot, p.swingAngle(at: swingTime)) } else if gathering { swing(foot, .pi / 2 - yaw + p.swingSide * 1.25) } else {
            figures.pose = body.moved(0.5, 8.6, -6.9).rolled(0.65)
            blade(from: -7, to: 8)
        }
    }

    /// Upright, with the grip on top.
    private func blade(from a: Float, to b: Float) {
        let sharp = player.damage > 1
        figures.box(V3(-1, a, -0.35), V3(1, b - 3, 0.35), Paint(sharp ? "i" : "s"), top: Paint("W"))
        figures.box(V3(-2.4, b - 3, -0.7), V3(2.4, b - 1.8, 0.7), Paint("O"))
        figures.box(V3(-0.6, b - 1.8, -0.6), V3(0.6, b + 1.2, 0.6), Paint("b"))
    }

    /// `swingProgress` between two steps.
    private var swingTime: Float { clamp(1 - (Float(player.swing) + 1 - blend) / Float(player.swingLength), 0, 1) }

    /// The blade is exactly as long as the sword reaches, and goes round as the game says.
    private func swing(_ foot: V3, _ a: Float) {
        let p = player, dir = V3(cos(a), 0, sin(a)), side = V3(-sin(a), 0, cos(a)), hand = foot + V3(0, 9, 0)
        let reach = p.reach, steel = Paint(p.damage > 1 ? "i" : "s"), bright = Paint("W")
        figures.pose = Pose()
        let root = hand + dir * 8, tip = hand + dir * (reach - 1), wide = side * 1.5, high = V3(0, 0.7, 0), end = hand + dir * (reach - 5)
        figures.quad(root + wide, root + high, end + high, end + wide, bright)
        figures.quad(root + high, root - wide, end - wide, end + high, steel)
        figures.triangle(end + wide, end + high, tip, bright)
        figures.triangle(end + high, end - wide, tip, steel)
        figures.quad(root + wide, root - wide, end - wide, end + wide, steel)
        figures.beam(hand + dir * 7.4 + side * 3.4, hand + dir * 7.4 - side * 3.4, 0.9, 0.9, Paint("O"))
        figures.beam(hand + dir * 3.6, hand + dir * 7, 0.7, 0.7, Paint("b"))
        // Light climbs from the hilt to the tip while it is held back.
        let gathered = p.spinning ? 1 : min(1, (Float(p.charge) - 1 + blend) / Float(p.chargeTime))
        if p.charge > 0 || p.spinning {
            let lit = hand + dir * lerp(8, reach - 1, gathered)
            figures.glow = 1
            figures.beam(root, lit, 1.9, 1.3, sides: 6, Paint("Y"))
            figures.glow = 0
            halo(lit, 5 + 8 * gathered, Light.lantern, 0.35 * gathered)
            shine(lit + V3(0, 4, 3), 24 + 26 * gathered, Light.lantern, 1.1 * gathered)
        }
        // A crescent hangs in the air behind it, and thins out.
        let progress = swingTime
        guard p.swing > 0, progress > 0.08 else { return }
        let fade = 1 - smoothstep(p.spinning ? 0.65 : 0.5, 0.95, progress), n = p.spinning ? 34 : 14
        let span = p.spinning ? min(5.2, progress * 9) : min(2.1, progress * 4)
        glows.material = .light
        for k in 0..<n {
            let t0 = Float(k) / Float(n), t1 = Float(k + 1) / Float(n)
            func rim(_ t: Float, _ r: Float) -> V3 { let b = a - p.swingSide * t * span; return hand + V3(cos(b) * r, 0, sin(b) * r) }
            let inner0 = reach - 12 * (1 - t0), inner1 = reach - 12 * (1 - t1), hot = Paint("Y"), cool = Paint(p.embers.contains(.autumn) ? "O" : "C")
            let s0 = (1 - t0) * fade * 0.9, s1 = (1 - t1) * fade * 0.9
            glows.corner(rim(t0, reach), hot, alpha: s0)
            glows.corner(rim(t1, reach), hot, alpha: s1)
            glows.corner(rim(t0, inner0), cool, alpha: 0)
            glows.corner(rim(t1, reach), hot, alpha: s1)
            glows.corner(rim(t1, inner1), cool, alpha: 0)
            glows.corner(rim(t0, inner0), cool, alpha: 0)
        }
        glows.material = .solid
    }

    // MARK: - Things in the air

    func addPickups() {
        for p in pickups where near(p.pos) {
            // Those that nobody fetched sink into the ground in the end.
            let f = spot(p.pos, p.z * 1.0), sunk = (1 - p.rise) * 9, turn = now * 0.06 + p.pos.x
            switch p.kind {
            case .coin:
                things.pose = at(f + V3(0, 4 - sunk, 0)).turned(turn)
                things.beam(V3(0, 0, -0.7), V3(0, 0, 0.7), 3.2, 3.2, sides: 12, Paint("y"))
                things.beam(V3(0, 0, -0.9), V3(0, 0, 0.9), 1.6, 1.6, sides: 4, Paint("Y"))
            case .heart:
                things.pose = at(f + V3(0, 5 - sunk, 0)).turned(sin(now * 0.04) * 0.6)
                for s in [Float(-1), 1] { things.blob(V3(s * 1.8, 1.2, 0), V3(2.5, 2.4, 1.7), Paint.ramp("rRP"), seed: 2, lumps: 0) }
                things.quad(V3(-4, 0.6, 0), V3(0, 0.4, 1.8), V3(4, 0.6, 0), V3(0, -4.4, 0), Paint("R"))
                things.quad(V3(4, 0.6, 0), V3(0, 0.4, -1.8), V3(-4, 0.6, 0), V3(0, -4.4, 0), Paint("r"))
            case .purse:
                things.pose = at(f)
                things.blob(V3(0, 4, 0), V3(5.4, 4.8, 4.8), Paint.ramp("bBt"), seed: 4, lumps: 0.07)
                things.post(0, 0, from: 7.6, to: 11, 1.8, 3.4, sides: 10, Paint("B"), top: Paint("b"))
                things.post(0, 0, from: 7.4, to: 8.8, 2.3, 2.3, sides: 10, Paint("y"))
                // It can be seen from afar, even at night.
                shine(f + V3(0, 12, 8), 64, Light.lantern, 1.3)
                halo(f + V3(0, 6, 0), 15, Light.lantern, 0.2)
            case .ember(let b):
                let e = f + V3(0, 8 + sin(now * 0.06) * 2, 0)
                ember(e, b, 1.1)
                shine(e + V3(0, 6, 8), 100, Self.emberLight(b), 1.6)
            }
        }
        things.pose = Pose()
    }

    func addProjectiles() {
        for p in projectiles where near(p.pos) {
            // They fly at chest height: the ground is eight pixels further down.
            let pos = p.pos - p.vel * (1 - blend), c = spot(pos + Vec2(0, 8), 9), yaw = Self.yaw(p.vel), age = Float(p.life) - blend
            sparks.glow = 1
            sparks.pose = at(c).turned(yaw)
            switch p.kind {
            case .ember, .dark, .returned:
                let dark = p.kind == .dark, back = p.kind == .returned
                let c1 = Paint.ramp(dark ? "pvV" : back ? "UCi" : "oOy"), color = dark ? Light.violet : back ? Light.ice : Light.fire
                sparks.blob(V3(0, 0, 0), 4.2, [c1[1], c1[1], c1[2]], seed: Int(age / 4) & 7, lumps: 0.12)
                sparks.blob(V3(0, 0.6, 2), 2.6, [Paint(dark ? "K" : back ? "W" : "Y")], seed: 1, lumps: 0.05, detail: 2)
                for k in 0..<3 {
                    let a = Float(k) * 2.1 + age * 0.3, long = 10 + sin(age * 0.6 + Float(k)) * 2
                    sparks.beam(V3(sin(a) * 2, cos(a) * 2, -1), V3(sin(a) * 1.2, cos(a) * 1.2, -long), 1.9, 0.1, sides: 4, c1[k % 2])
                }
                shine(c + V3(0, 6, 4), dark ? 42 : 52, color, 1.3)
                halo(c, 14, color, 0.35)
            case .flameWave:
                // A crescent of fire as wide as what it burns.
                let power = min(1, age / 12), n = 8
                for k in 0..<n {
                    let a = (Float(k) / Float(n) - 0.5) * 2.4, b = (Float(k + 1) / Float(n) - 0.5) * 2.4
                    func on(_ t: Float, _ r: Float, _ y: Float) -> V3 { V3(sin(t) * r, y, cos(t) * r - 6) }
                    let high = (6 + sin(age * 0.8 + Float(k) * 1.7) * 2.5) * power * cos((a + b) / 2 * 0.8)
                    sparks.quad(on(a, 12, -5), on(b, 12, -5), on(b, 11, high * 0.4), on(a, 11, high * 0.4), Paint("y"))
                    sparks.triangle(on(a, 11, high * 0.4), on(b, 11, high * 0.4), on((a + b) / 2, 8, high), Paint("O"))
                    sparks.triangle(on(a, 12, -5), on(b, 12, -5), on((a + b) / 2, 15, -6), Paint("Y"))
                }
                shine(c + V3(0, 6, 4), 70, Light.fire, 1.5 * power)
                halo(c, 22, Light.fire, 0.3 * power)
            }
            sparks.glow = 0
            sparks.pose = Pose()
        }
    }

    func addHazards() {
        for h in hazards where near(h.pos) {
            switch h.kind {
            case .frost: frost(h)
            case .embers: embers(h)
            case .thorns:
                things.pose = at(spot(h.pos)).turned(h.pos.x).scaled(0.8)
                things.thorn(h.grown, Int(h.pos.x) & 3)
                things.pose = Pose()
            }
        }
        sparks.pose = Pose()
    }

    /// A patch of coals with small flames.
    private func embers(_ h: Hazard) {
        let power = h.strength, heat = h.heat, noise = Noise(seed: 718), x = Int(h.pos.x), y = Int(h.pos.y)
        guard power > 0.02 else { return }
        // Scorched ground, a little above the real one.
        sparks.pose = Pose()
        func rim(_ k: Int) -> V3 {
            let a = Float(k % 14) / 14 * 2 * .pi
            return spot(h.pos + Vec2(angle: a, length: h.radius * power * (1.1 + noise.cell(x + k % 14, y + 5) * 0.4)), 0.5)
        }
        let middle = spot(h.pos, 0.8)
        for k in 0..<14 { sparks.triangle(middle, rim(k + 1), rim(k), Paint("K").mixed(Paint("d"), 0.5)) }
        for k in 0..<17 {
            let a = Float(k) * 2.4, out = h.radius * ((Float(k) + 0.5) / 17).squareRoot() * 0.95, lump = noise.cell(x + k, y)
            let breath = 0.8 + sin(now * 0.05 + lump * 6.28) * 0.2
            sparks.pose = at(spot(h.pos + Vec2(angle: a, length: out))).turned(lump * 6)
            sparks.glow = heat * breath * 0.6
            let size = (2 + lump * 1.5) * power
            sparks.block(V3(0, size * 0.3, 0), V3(size, size * 0.6, size * 0.8), Paint("d").mixed(Paint(k % 4 == 0 ? "O" : k % 2 == 0 ? "o" : "R"), heat * breath), taper: size * 0.35)
        }
        sparks.glow = 1
        for k in 0..<5 where heat > 0.05 {
            let a = Float(k) * 2.5 + noise.cell(x, y + k) * 2, tall = (5 + sin(now * 0.16 + Float(k) * 1.9) * 1.6 + (k == 0 ? 3 : 0)) * heat
            sparks.pose = at(spot(h.pos + Vec2(angle: a, length: k == 0 ? 0 : 6.5)))
            let lean = V3(sin(now * 0.11 + Float(k)) * 1.2, tall, 0)
            sparks.beam(V3(0, 0, 0), lean, 1.7 * heat, 0.05, sides: 5, Paint("o"))
            sparks.beam(V3(0, 0.2, 0.9), lean * 0.62 + V3(0, 0, 0.9), 1.1 * heat, 0.05, sides: 5, Paint("O"))
        }
        sparks.glow = 0
        shine(spot(h.pos, 10), 36, Light.fire, heat * 0.45)
        halo(spot(h.pos, 2), h.radius * 1.7, Light.fire, 0.12 * heat)
    }

    /// Splinters of ice break out of the ground in a ring that widens.
    private func frost(_ h: Hazard) {
        let power = h.strength, r = h.radius - 1.7 * (1 - blend), n = 56, noise = Noise(seed: 717)
        guard power > 0.02 else { return }
        // Blue enough to stand out from snow.
        sparks.glow = 0.3
        for k in 0..<n {
            let a = (Float(k) + noise.cell(k, 3) * 0.6) / Float(n) * 2 * .pi, way = Vec2(angle: a), tall = (8 + noise.cell(k, 5) * 9) * power
            sparks.pose = at(spot(h.pos + way * (r + noise.cell(k, 7) * 3))).turned(Self.yaw(way)).pitched(0.3 + noise.cell(k, 9) * 0.3)
            sparks.post(0, 0, from: -2, to: tall, 2.2 + noise.cell(k, 11), 0.05, sides: 4, Paint(["C", "U", "c"][k % 3]))
        }
        sparks.glow = 0
        // A breath of cold follows it.
        glows.pose = Pose()
        glows.material = .light
        for k in 0..<n {
            func rim(_ k: Int, _ r: Float) -> V3 { spot(h.pos + Vec2(angle: Float(k) / Float(n) * 2 * .pi, length: max(0, r)), 1.2) }
            let cold = Paint("C"), on = 0.4 * power
            glows.corner(rim(k, r), cold, alpha: on)
            glows.corner(rim(k + 1, r), cold, alpha: on)
            glows.corner(rim(k, r - 16), cold, alpha: 0)
            glows.corner(rim(k + 1, r), cold, alpha: on)
            glows.corner(rim(k + 1, r - 16), cold, alpha: 0)
            glows.corner(rim(k, r - 16), cold, alpha: 0)
        }
        glows.material = .solid
    }

    private static let hot = Set(Pal.ramp("oOyYvV"))

    func addParticles() {
        for (k, p) in particles.enumerated() where near(p.pos) {
            let c = p.ramp[min(p.ramp.count - 1, (p.maxLife - p.life) * p.ramp.count / max(1, p.maxLife))]
            let pos = p.pos - p.vel * (1 - blend), left = (Float(p.life) - blend) / Float(max(1, p.maxLife))
            // They shrink to nothing instead of going out.
            let s = (p.size > 1 ? 1.35 : 0.85) * min(1, left * 2.5)
            guard s > 0.05 else { continue }
            sparks.glow = Self.hot.contains(c) ? 1 : 0
            let a = now * 0.1 + Float(k)
            sparks.pose = at(spot(pos + Vec2(0, 8), 8.5 + p.z)).turned(a).pitched(a * 0.7)
            sparks.block(V3(0, 0, 0), V3(s, s, s), Paint(index: c))
        }
        sparks.glow = 0
        sparks.pose = Pose()
    }

    /// Flakes, leaves and fireflies. Where each one is depends only on the time, and they are fixed to the world.
    func addWeather(_ area: Area) {
        let biome = phase == .title ? Biome.meadow : world.biome(Tile(camera)), night = ambient.g < 0.6, noise = Noise(seed: 4242)
        let wide = area.east - area.west + 40, deep = area.south - area.north + 60, high: Float = 150
        func wrap(_ v: Float, _ n: Float) -> Float { let m = v.truncatingRemainder(dividingBy: n); return m < 0 ? m + n : m }
        let each = biome == .snow ? 300 : biome == .autumn ? 70 : night ? 34 : 0
        let count = Int(Float(each) * wide * deep / 260_000)
        var lit = 0
        for i in 0..<count {
            let a = noise.cell(i, 1), b = noise.cell(i, 2), s = noise.cell(i, 3), c = noise.cell(i, 4)
            switch biome {
            case .snow, .autumn:
                let snow = biome == .snow, fall = snow ? 0.45 + s * 0.4 : 0.22 + s * 0.2, drift: Float = snow ? 0.2 + s * 0.25 : 0.35
                let x = area.west - 20 + wrap(a * wide + sin(now * 0.02 + s * 9) * 9 - now * drift - area.west, wide)
                let z = area.north - 30 + wrap(b * deep + cos(now * 0.017 + s * 7) * 6 - area.north, deep)
                let y = high - wrap(c * high + now * fall, high) + relief.height(x, z)
                // They grow as they come in above, and are gone by the time they land.
                let k = min(1, min(high - (y - relief.height(x, z)), y - relief.height(x, z)) / 14), turn = now * 0.03 * (0.5 + s) + s * 40
                sparks.pose = Pose().moved(x, y, z).turned(turn).pitched(turn * 0.8)
                let r = (snow ? 0.7 + s * 0.6 : 1.7) * k
                if snow { sparks.glow = 0.5; sparks.block(V3(0, 0, 0), V3(r, r, r) * 0.8, Paint("W")); sparks.glow = 0 } else {
                    sparks.quad(V3(-r, 0, 0), V3(0, 0.3, r * 0.7), V3(r, 0, 0), V3(0, 0.3, -r * 0.7), Paint(["o", "O", "R", "y"][i & 3]))
                }
            default:
                let x = area.west - 20 + wrap(a * wide + sin(now * 0.013 + s * 20) * 26 - area.west, wide)
                let z = area.north - 30 + wrap(b * deep + cos(now * 0.017 + a * 20) * 18 - area.north, deep)
                let shine = smoothstep(-0.2, 0.7, sin(now * 0.05 + s * 30))
                guard shine > 0.02 else { continue }
                let y = relief.height(x, z) + 9 + c * 16 + sin(now * 0.02 + c * 30) * 4, color = biome == .fen ? Light.moss : RGB(1, 0.95, 0.5)
                sparks.pose = Pose()
                sparks.glow = 1
                sparks.block(V3(x, y, z), V3(0.7, 0.7, 0.7) * shine, Paint(biome == .fen ? "i" : "Y"))
                sparks.glow = 0
                halo(V3(x, y, z), 7, color, 0.35 * shine)
                if lit < 8 { lit += 1; self.shine(V3(x, y, z), 20, color, 0.8 * shine) }
            }
        }
        sparks.pose = Pose()
    }

    // MARK: - The ending

    func addEnding() {
        let gold = RGB(1.0, 0.80, 0.42), t = Float(phaseTicks) - 1 + blend
        if phase == .kingFalls {
            let (pos, ground) = sun, since = t - Float(Game.sunBursts)
            let at = spot(ground, ground.y - pos.y), building = smoothstep(0, Float(Game.sunBursts), t), gone = smoothstep(0, 90, since)
            shine(at + V3(0, 0, 12), lerp(100, 300, building), RGB.mix(Light.violet, Light.lantern, building), lerp(1.4, 2.6, building))
            let swell: Float = since < 0 ? building * building : 1 + 0.5 * smoothstep(0, 12, since) * (1 - gone)
            beams(at, 60 + 220 * building, gold, 0.5 * swell * (1 - gone * 0.75))
            if since >= 0 { spread(ground, since, speed: 4.2, fadeBy: 95, gold) }
            let inside = 8 * smoothstep(50, Float(Game.sunBursts), t), landing = smoothstep(Float(Game.sunLeaves), Float(Game.sunLands), t)
            let r = lerp(inside + 7 * smoothstep(0, 14, since), 6, landing)
            guard r > 1 else { return }
            sparks.glow = 1
            sparks.pose = self.at(at).turned(now * 0.03).pitched(now * 0.02)
            sparks.blob(V3(0, 0, 0), r, Paint.ramp("OyYY"), seed: 1, lumps: 0.04)
            sparks.pose = Pose()
            sparks.glow = 0
            halo(at, r * 4.5, gold, 0.7)
        } else if phase == .victory {
            let fade = 1 - smoothstep(40, 230, t), power = lerp(0.25, 1, smoothstep(0, 24, t)) * fade
            beams(spot(lanternPos, 44), 280, gold, 0.4 * power)
            spread(lanternPos, t, speed: 2.6, fadeBy: 170, gold)
        }
    }

    private func beams(_ p: V3, _ radius: Float, _ color: RGB, _ strength: Float) {
        guard strength > 0.01 else { return }
        let paint = Paint(color), turn = now * 0.012, c = p + Self.back * 8
        glows.material = .light
        for k in 0..<11 {
            let a = Float(k) / 11 * 2 * .pi + turn * (k % 2 == 0 ? 1 : 0.7), half: Float = 0.07 + Float(k % 3) * 0.035, r = radius * (0.7 + Float(k * 7 % 5) * 0.09)
            func out(_ t: Float) -> V3 { let x: V3 = Self.right * cos(t), y: V3 = Self.up * sin(t); return c + (x + y) * r }
            glows.corner(c, paint, alpha: strength)
            glows.corner(out(a - half), paint, alpha: 0)
            glows.corner(out(a + half), paint, alpha: 0)
        }
        glows.material = .solid
        halo(p, radius * 0.5, color, strength * 0.7)
    }

    private func spread(_ p: Vec2, _ age: Float, speed: Float, fadeBy: Float, _ color: RGB) {
        let power = smoothstep(0, 8, age) * (1 - smoothstep(fadeBy * 0.35, fadeBy, age))
        if power > 0 { roll(p, radius: age * speed, width: 34 + age * 0.45, color: color, strength: 2.4 * power) }
    }

    // MARK: - Signs

    /// The same little sign as in the pixel art, standing in the world, so it glides with whatever it is about.
    func addPrompt() {
        guard let p = prompt else { return }
        let s = p.sign, foot = spot(p.foot, p.height + 3)
        signs.glow = 1
        signs.grain = 0
        for y in 0..<s.height {
            var x = 0
            while x < s.width {
                let c = s[x, y]
                var end = x + 1
                while end < s.width, s[end, y] == c { end += 1 }
                if c != 0 {
                    let left: V3 = Self.right * (Float(x) - Float(s.width) / 2), right: V3 = Self.right * (Float(end) - Float(s.width) / 2)
                    let top: V3 = foot + Self.up * Float(s.height - y), bottom: V3 = foot + Self.up * Float(s.height - y - 1)
                    signs.quad(top + left, bottom + left, bottom + right, top + right, Paint(index: c))
                }
                x = end
            }
        }
        signs.glow = 0
    }
}
