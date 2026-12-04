/// Finding charms, wearing them, and the fights over those that are guarded.
extension Game {
    func wear(_ c: Charm?) {
        guard c != player.charm else { return }
        player.charm = c
        player.charge = 0
        player.hp = min(player.hp, player.maxHP)
        if let c {
            charmAge = 0
            play(.fanfare)
            showBanner(c.name, "Change it at the Great Lantern")
        } else {
            play(.confirm)
        }
    }

    func openCharm(_ k: Int) {
        let site = world.charms[k], c = site.charm
        guard site.free else {
            guard site.puzzle != nil else { return say("Overgrown chest", ["Thorns hold it shut."]) }
            let text = "Thorns hold it shut. They run along the floor, all the way to the plates."
            return strayed(k) ? say("Overgrown chest", [text, "Send the stones back to where they were?"], offer: .sendHome(k)) : say("Overgrown chest", [text])
        }
        world.props[site.chest].active = false
        player.charms.insert(c)
        play(.chest)
        burst(site.tile.center, "WYy", count: 20, speed: 1.8)
        let instead = player.charm.map { " instead of the \($0.name)" } ?? ""
        say(c.name, [c.effect, "You can wear one charm at a time, and change it at the Great Lantern. Wear it now\(instead)?"], offer: .wear(c))
    }

    // MARK: - At the lantern

    /// Lists what there is to wear.
    func askForCharm(after pages: [String] = []) {
        // Embedded Swift cannot turn a list of charms into one that may hold nothing.
        wardrobe.charms = []
        for c in Charm.allCases where player.charms.contains(c) { wardrobe.charms.append(c) }
        wardrobe.charms.append(nil)
        wardrobe.choice = wardrobe.charms.firstIndex { $0 == player.charm } ?? 0
        say("Great Lantern", pages + [charmQuestion], offer: .charms)
    }

    private var charmQuestion: String { wardrobe.charms[wardrobe.choice].map { $0.effect + " Wear it?" } ?? "Nothing but you and your sword. Wear no charm?" }

    /// Whether the list is open now.
    var offersCharms: Bool {
        guard let d = dialogue, case .charms? = d.offer else { return false }
        return d.page == d.pages.count - 1
    }

    /// Another one in the list, whose text then replaces the one before.
    func chooseCharm(_ k: Int) {
        guard offersCharms, wardrobe.charms.indices.contains(k), k != wardrobe.choice, var d = dialogue else { return }
        wardrobe.choice = k
        d.pages[d.page] = charmQuestion
        d.shown = d.pages[d.page].count
        dialogue = d
        play(.blip)
    }

    // MARK: - Out there

    /// The thorns are gone, as if they had been for a long time.
    func unseal(_ k: Int) {
        world.charms[k].free = true
        world.charms[k].thorns = 0
        settleStones(k)
    }

    func free(_ k: Int) {
        world.charms[k].free = true
        play(.cleansed)
        burst(world.charms[k].tile.center, "lhVv", count: 30, speed: 2)
        showBanner("The thorns let go", "")
    }

    func updateCharmSites() {
        for k in world.charms.indices {
            if world.charms[k].free { world.charms[k].thorns = max(0, world.charms[k].thorns - 1 / CharmSite.thornsSink) }
            if world.charms[k].puzzle != nil { updatePuzzle(k) } else { updateGuards(k) }
        }
    }

    /// They rise out of the ground, as in a shrine, but there are no walls.
    private static func guards(of c: Charm) -> [[EnemyKind]] {
        switch c {
        // Many at once, for those who spin.
        case .feather, .whirlwind: [[.slime, .slime, .slime, .husk, .husk], [.slime, .slime, .slime, .slime, .bat, .bat, .husk, .husk],
                                     [.golem, .slime, .slime, .slime, .bat, .bat, .bat, .husk, .husk]]
        case .glassHeart: [[.golem, .bat, .bat, .bat], [.golem, .golem, .slime, .slime, .husk, .husk],
                            [.golem, .golem, .golem, .bat, .bat, .husk, .husk]]
        }
    }

    private func updateGuards(_ k: Int) {
        let site = world.charms[k], c = site.tile.center, far = player.pos.distance(to: c)
        guard !site.free else { return }
        guard activeSite == k else {
            guard activeSite == nil, activeShrine == nil, !bossActive, far < 62 else { return }
            activeSite = k
            wave = 0
            waveDelay = 30
            play(.roar)
            return showBanner("The chest is guarded", "Beat them all")
        }
        // Whoever runs far enough gets away, and it starts over the next time. The guards are monsters like any others then.
        if far > 260 {
            for i in enemies.indices where enemies[i].site == k { enemies[i].site = nil }
            activeSite = nil
            return
        }
        let plan = Self.guards(of: site.charm).map { $0 + [EnemyKind.bat, .husk].prefix(difficulty.crowd) }
        guard enemies.count(where: { $0.site == k }) <= (wave < plan.count && wave > 0 ? 1 : 0) else { return }
        if waveDelay > 0 { waveDelay -= 1; return }
        guard wave < plan.count else {
            activeSite = nil
            calmHazards()
            return free(k)
        }
        for (j, kind) in plan[wave].enumerated() {
            var a = Float(j) / Float(plan[wave].count) * 2 * .pi + rng.range(0, 1), p = c + Vec2(angle: a, length: 52)
            // Not on top of the player, and not inside a stone.
            for _ in 0..<12 where p.distance(to: player.pos) < 40 || world.blocked(p, half: kind.half, flying: kind.flies) {
                a += 0.6
                p = c + Vec2(angle: a, length: 52)
            }
            let e = spawn(kind, biome: world.biome(site.tile), at: p)
            enemies[e].site = k
            enemies[e].state = .spawning
            enemies[e].timer = 45
        }
        wave += 1
        waveDelay = 40
        play(.summon)
    }
}
