/// Keeps a journey from one day to the next, as a few lines of text. Whoever runs the game stores them.
///
/// It is not a snapshot: monsters, projectiles and cut grass are forgotten, and nobody wakes in the middle of a fight.
extension Game {
    /// Steps between two saves.
    static let saveInterval = 300

    /// The journey so far, every few seconds and whenever something changes, such as when the game is paused. Otherwise nil.
    public func saveIfDue() -> [UInt8]? {
        let idle = phase == .paused || phase == .map
        guard phase != .title, phase != savedPhase || !idle && tick - savedAt >= Self.saveInterval else { return nil }
        savedPhase = phase
        savedAt = tick
        return save()
    }

    /// The journey so far, or nothing before it has begun.
    public func save() -> [UInt8] {
        guard phase != .title else { return [] }
        var out: [UInt8] = []
        func line(_ name: String, _ values: [Int]) {
            out.append(contentsOf: name.utf8)
            for v in values { out.append(32); out.append(contentsOf: String(v).utf8) }
            out.append(10)
        }
        func lands(_ has: (Biome) -> Bool) -> [Int] { Biome.allCases.filter(has).map { $0.rawValue } }
        out.append(contentsOf: SavedLines.header.utf8)
        out.append(10)
        // Larger than an `Int` in the browser.
        out.append(contentsOf: ("seed " + String(seed)).utf8)
        out.append(10)
        line("size", [world.size])
        line("layout", [layout])
        line("difficulty", [difficulty.rawValue])
        let fighting = bossActive || bossNight || phase == .kingFalls, p = restingPlace, won = lanternLit || phase == .kingFalls
        line("at", [Int(p.x), Int(p.y)])
        line("time", [Int((fighting ? (won ? 0.30 : 0.36) : timeOfDay) * 10_000)])
        line("health", [player.hp > 0 && phase != .dead ? player.hp : player.maxHP, player.vessel])
        // The one that is worn, and then all of them.
        line("charms", [player.charm?.rawValue ?? -1] + Charm.allCases.filter(player.charms.contains).map { $0.rawValue })
        line("freed", world.charms.filter { $0.free }.map { $0.charm.rawValue })
        // A gift that is still being talked about counts as given, because it is only offered once.
        line("belongings", [player.coins, player.damage, player.cakes, min(Player.potionLimit, player.potions + (dialogue?.gift ?? 0))])
        line("embers", lands(player.embers.contains))
        line("cleansed", lands { b in world.shrines.contains { $0.biome == b && $0.cleared } })
        line("lit", [won ? 1 : 0])
        line("talks", npcs.map { $0.talks })
        line("stats", [stats.ticks, stats.kills, stats.deaths, stats.damageTaken, stats.grassCut, stats.chests, stats.potions, stats.earned, stats.king ?? -1])
        for b in Biome.allCases { if let t = stats.shrines[b] { line("shrine", [b.rawValue, t]) } }
        for item in pickups { if case .purse(let coins) = item.kind { line("purse", [coins, Int(item.pos.x), Int(item.pos.y)]) } }
        line("chests", world.props.filter { $0.kind == .chest && $0.variant == 0 && !$0.active }.map { $0.tile.y * world.size + $0.tile.x })
        // How many tiles in a row are unknown, then known, and so on.
        var runs: [Int] = [], known = false, n = 0
        for seen in explored.cells {
            if seen != known { runs.append(n); n = 0; known = seen }
            n += 1
        }
        runs.append(n)
        line("explored", runs)
        return out
    }

    /// Where the journey goes on: here, unless there is a fight.
    private var restingPlace: Vec2 {
        if phase == .dead || player.hp <= 0 || bossActive || phase == .kingFalls || phase == .victory { return villageRespawn }
        if let k = activeSite {
            // Out of sight of its guards.
            let c = world.charms[k].tile.center
            for n in 0..<32 {
                let p = c + Vec2(angle: Float(n) * .pi / 4, length: 92 + Float(n / 8) * 16)
                if !world.blocked(p, half: Player.half, flying: false) { return p }
            }
            return villageRespawn
        }
        guard let s = activeShrine else { return player.pos }
        // The first open spot outside the gate.
        let shrine = world.shrines[s]
        for k in 0..<30 {
            let p = shrine.center.center + shrine.gate * (Shrine.wallOuter + 20 + Float(k) * 4)
            if !world.blocked(p, half: Player.half, flying: false) { return p }
        }
        return villageRespawn
    }

    /// Nil if this is not a save that can be read. It may be damaged or have been edited, so every value is checked.
    public convenience init?(saved: [UInt8]) {
        guard let saved = SavedLines(saved) else { return nil }
        let lines = saved.lines, seed = saved.seed, size = saved.size, at = saved.at, health = saved.health, things = saved.things
        func values(_ name: String, _ count: Int) -> [Int]? { saved.values(name, count) }
        self.init(seed: seed, size: size, difficulty: saved.difficulty)
        hasSave = true

        let most = 1_000_000
        player.vessel = clamp(health[1], 2, 40) / 2 * 2
        if let worn = values("charms", 1) {
            player.charms = Set(worn.dropFirst().compactMap { Charm(rawValue: $0) })
            player.charm = Charm(rawValue: worn[0]).flatMap { player.charms.contains($0) ? $0 : nil }
        }
        let freed = values("freed", 0) ?? []
        for k in world.charms.indices {
            let found = player.charms.contains(world.charms[k].charm)
            if found { world.props[world.charms[k].chest].active = false }
            if found || freed.contains(world.charms[k].charm.rawValue) { unseal(k) }
        }
        player.hp = clamp(health[0], 1, player.maxHP)
        player.coins = clamp(things[0], 0, most)
        player.damage = clamp(things[1], 1, 2)
        player.cakes = clamp(things[2], 0, Self.cakeLimit)
        player.potions = clamp(things[3], 0, Player.potionLimit)
        if let t = values("time", 1) { timeOfDay = Float(clamp(t[0], 0, 9999)) / 10_000 }
        lanternLit = values("lit", 1)?[0] == 1
        for (i, n) in (values("talks", 0) ?? []).enumerated() where npcs.indices.contains(i) { npcs[i].talks = clamp(n, 0, most) }
        // Far below what an `Int` holds in the browser, since they go on counting.
        func count(_ n: Int) -> Int { clamp(n, 0, 1_000_000_000) }
        if let s = values("stats", 9) {
            (stats.ticks, stats.kills, stats.deaths, stats.damageTaken) = (count(s[0]), count(s[1]), count(s[2]), count(s[3]))
            (stats.grassCut, stats.chests, stats.potions, stats.earned) = (count(s[4]), count(s[5]), count(s[6]), count(s[7]))
            stats.king = s[8] >= 0 ? count(s[8]) : nil
        }
        for l in lines where l.name == "shrine" && l.values.count == 2 { if let b = Biome(rawValue: l.values[0]) { stats.shrines[b] = count(l.values[1]) } }
        let embers = values("embers", 0) ?? [], cleansed = values("cleansed", 0) ?? []
        for s in world.shrines.indices {
            let b = world.shrines[s].biome
            if embers.contains(b.rawValue) { player.embers.insert(b) }
            world.shrines[s].cleared = cleansed.contains(b.rawValue) || player.embers.contains(b)
            // It still lies where it fell.
            if world.shrines[s].cleared && !player.embers.contains(b) {
                pickups.append(Pickup(kind: .ember(b), pos: world.shrines[s].center.center + Vec2(0, 14), vel: .zero, z: 24, vz: 0))
            }
        }

        // A newer version may build another island from the same seed. Then only what is carried along still makes sense.
        let same = values("layout", 1)?[0] == layout
        for l in lines where l.name == "purse" && l.values.count == 3 {
            let coins = clamp(l.values[0], 0, most), p = Vec2(Float(clamp(l.values[1], 0, most)), Float(clamp(l.values[2], 0, most)))
            if same && world.contains(Tile(p)) { pickups.append(Pickup(kind: .purse(coins), pos: p, vel: .zero)) } else { player.coins = min(most, player.coins + coins) }
        }
        if same {
            for i in values("chests", 0) ?? [] where i >= 0 && i < world.size * world.size {
                if let id = world.prop(Tile(i % world.size, i / world.size)), world.props[id].kind == .chest, world.props[id].variant == 0 { world.props[id].active = false }
            }
            var i = 0, known = false
            for n in values("explored", 0) ?? [] {
                let end = min(world.size * world.size, i + clamp(n, 0, world.size * world.size))
                if known { for k in i..<end { explored[Tile(k % world.size, k / world.size)] = true } }
                i = end
                known.toggle()
            }
            let p = Vec2(Float(clamp(at[0], 0, most)), Float(clamp(at[1], 0, most)))
            if world.contains(Tile(p)), !world.blocked(p, half: Player.half, flying: false) { player.pos = p }
        }
        previousPlayerPos = player.pos
        rng = RNG(seed: seed ^ 0x5EED ^ UInt64(stats.ticks) << 20)
    }

    /// Tells one island from another, also if the seed is the same.
    static func layout(of w: World) -> Int {
        var h: UInt32 = 2_166_136_261
        for g in w.ground.cells { h = (h ^ UInt32(g.rawValue)) &* 16_777_619 }
        for p in w.props where p.kind == .chest && p.variant == 0 { h = (h ^ UInt32(p.tile.y * w.size + p.tile.x)) &* 16_777_619 }
        // Fits an `Int` everywhere.
        return Int(h >> 1)
    }

    /// Leaves the title screen.
    public func begin() {
        play(.confirm)
        enter(.playing)
        guard hasSave else { return showBanner(Biome.meadow.name, "Find the elder by the Great Lantern") }
        arrive(in: world.biome(Tile(player.pos)))
        // It may be far from the village, so the camera does not travel there.
        snapCamera()
        showBanner(lastBiome.name, "Your lantern still burns")
    }
}

/// The lines of a save, before anything is made of them.
struct SavedLines {
    static let header = "emberwick-save 1"
    let lines: [(name: String, values: [Int])]
    // Without these, there is no journey.
    let seed: UInt64, size: Int, at: [Int], health: [Int], things: [Int]

    init?(_ saved: [UInt8]) {
        var lines: [(name: String, values: [Int])] = [], seed: UInt64?, first = true
        for raw in saved.split(separator: 10) {
            if first {
                guard Array(raw) == Array(Self.header.utf8) else { return nil }
                first = false
                continue
            }
            let w = Theme.words(raw)
            guard let name = w.first else { continue }
            if name == "seed" { if w.count == 2 { seed = UInt64(w[1]) } } else { lines.append((name, w.dropFirst().compactMap { Int($0) })) }
        }
        self.lines = lines
        guard let seed, let size = Self.values(lines, "size", 1)?[0], World.sizes.contains(size), let at = Self.values(lines, "at", 2),
              let health = Self.values(lines, "health", 2), let things = Self.values(lines, "belongings", 4) else { return nil }
        (self.seed, self.size, self.at, self.health, self.things) = (seed, size, at, health, things)
    }

    private static func values(_ lines: [(name: String, values: [Int])], _ name: String, _ count: Int) -> [Int]? {
        guard let l = lines.first(where: { $0.name == name }), l.values.count >= count else { return nil }
        return l.values
    }
    /// Journeys from before there was a choice are normal ones.
    var difficulty: Difficulty { values("difficulty", 1).flatMap { Difficulty(rawValue: $0[0]) } ?? .normal }
    /// Nil if there are fewer than `count`.
    func values(_ name: String, _ count: Int) -> [Int]? { Self.values(lines, name, count) }
}

/// What a menu says about a journey. It comes out of the save alone, since building the island takes a while.
struct Journey: Equatable, Sendable {
    let seed: UInt64
    let embers: [Biome]
    let hearts: Int, ticks: Int
    let won: Bool
    let difficulty: Difficulty

    init?(_ saved: [UInt8]) {
        guard let s = SavedLines(saved) else { return nil }
        seed = s.seed
        let has = s.values("embers", 0) ?? []
        embers = Biome.allCases.filter { has.contains($0.rawValue) }
        hearts = clamp(s.health[1], 2, 40) / 2
        ticks = clamp(s.values("stats", 1)?[0] ?? 0, 0, 1_000_000_000)
        won = s.values("lit", 1)?[0] == 1
        difficulty = s.difficulty
    }
}
