/// Shortcuts for trying things out. The platform layers offer them on the number
/// keys, but only when asked to. The raw value is the key.
public enum Cheat: Int, CaseIterable, Sendable {
    case invincible, village, cinderwood, mirefen, rimefell, boss, ending, chest, riches, time

    var label: String {
        switch self {
        case .invincible: "Invincible on / off"
        case .village: "Village, then the huts"
        case .cinderwood: "Cinderwood shrine"
        case .mirefen: "Mirefen shrine"
        case .rimefell: "Rimefell shrine"
        case .boss: "Final boss"
        case .ending: "Ending"
        case .chest: "Charms, then chests"
        case .riches: "Money, potions, health"
        case .time: "Next time of day"
        }
    }
}

extension Game {
    public func cheat(_ c: Cheat) {
        switch c {
        case .invincible:
            invincible.toggle()
            showBanner(invincible ? "Invincible" : "Mortal again", "")
        case .village:
            // Pressed again and again, it goes from one to the next.
            let stops = [villageRespawn] + world.huts.map { Tile($0.x + 2, $0.y + 2).center + Vec2(0, 20) }
            let next = (stops.firstIndex { $0.distance(to: player.pos) < 60 } ?? -1) + 1
            jump(to: stops[next % stops.count], next % stops.count == 0 ? "Village" : "Hut")
        case .cinderwood: visitShrine(.autumn)
        case .mirefen: visitShrine(.fen)
        case .rimefell: visitShrine(.snow)
        case .boss: summonKing()
        case .ending:
            summonKing()
            if let king = enemies.first(where: { $0.kind == .king }) { kingFalls(king) }
        case .chest:
            if let site = world.charms.first(where: { world.props[$0.chest].active }) {
                let below = site.puzzle == nil ? 110 : Float((StonePuzzle.rows + 2) * tileSize)
                return jump(to: site.tile.center + Vec2(0, below), site.charm.name)
            }
            let left = world.props.filter { $0.kind == .chest && $0.active }
            guard let next = left.min(by: { $0.tile.center.distance(to: player.pos) < $1.tile.center.distance(to: player.pos) }) else {
                return showBanner("No chests left", "")
            }
            jump(to: next.tile.center + Vec2(0, 14), "Chest")
        case .riches:
            player.coins += 250
            player.potions = Player.potionLimit
            player.hp = player.maxHP
            play(.coin)
        case .time:
            // During the fight it is always midnight.
            guard !bossActive, !bossNight else { return }
            let stops: [(at: Float, name: String)] = [(0.30, "Morning"), (0.50, "Noon"), (0.74, "Evening"), (0.95, "Night")]
            let next = stops.first { $0.at > timeOfDay + 0.01 } ?? stops[0]
            timeOfDay = next.at
            showBanner(next.name, "")
        }
    }

    /// Ends whatever is going on and carries on playing at `p`.
    private func jump(to p: Vec2, _ name: String) {
        resume(at: p)
        dialogue = nil
        pickups.removeAll { !$0.lasts || $0.isEmber }
        arrive(in: world.biome(Tile(p)))
        showBanner(name, "")
    }

    /// To the path outside the gate, with the shrine as if never visited.
    private func visitShrine(_ b: Biome) {
        guard let s = world.shrines.firstIndex(where: { $0.biome == b }) else { return }
        world.shrines[s].cleared = false
        if player.embers.remove(b) != nil { player.vessel -= 2 }
        let c = world.shrines[s].center, way = (world.village.center - c.center).normalized
        // The first open spot beyond the walls.
        var p = c.center + way * 140
        while world.blocked(p, half: Player.half, flying: false) { p += way * 4 }
        jump(to: p, b.name)
    }

    private func summonKing() {
        for s in world.shrines.indices {
            world.shrines[s].cleared = true
            if player.embers.insert(world.shrines[s].biome).inserted { player.vessel += 2 }
        }
        lanternLit = false
        jump(to: villageRespawn, "")
        beginBoss()
    }
}
