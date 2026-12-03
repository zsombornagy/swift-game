/// Everything the game draws, by name. The sprite page of the browser version
/// (docs/sprites.html) shows this list, so people can say which drawing they mean.
///
/// Pictures come from the same code as in the game. A test fails when a drawing
/// in this folder is missing here.
public final class Catalog {
    public struct Entry {
        public let group: String, name: String
        /// What it is called in the source.
        public let code: String
        /// How many versions there are, and how many steps of 1/60 s an animation takes.
        public let looks: Int, steps: Int
        let draw: (_ look: Int, _ step: Int) -> Sprite

        /// The drawings it is made of, as themes call them, from `code`: `Scenery.trees[.meadow]` is `trees.meadow`.
        /// Some name a whole set, such as `hero`, and some name code that draws, which no theme can replace.
        public var parts: [String] {
            var out: [String] = [], word: [UInt8] = []
            for c in Array(code.utf8) + [UInt8(ascii: ",")] {
                switch c {
                case UInt8(ascii: ","):
                    // Without the type in front.
                    if let first = word.first, first < 97, let dot = word.firstIndex(of: UInt8(ascii: ".")) { word.removeFirst(dot + 1) }
                    out.append(String(decoding: word, as: UTF8.self))
                    word = []
                case UInt8(ascii: "["): if word.last != UInt8(ascii: ".") { word.append(UInt8(ascii: ".")) }
                case UInt8(ascii: "."): if word.last != UInt8(ascii: ".") { word.append(c) }
                case UInt8(ascii: "]"), UInt8(ascii: " "): break
                default: word.append(c)
                }
            }
            return out
        }
    }

    public private(set) var entries: [Entry] = []
    /// Animations are drawn by a game that nobody plays.
    private let stage = PixelRenderer(Game(seed: 1, size: World.sizes.lowerBound))

    /// Where things stand on it: far enough from the edges for a whole shrine.
    private static let spot = 200

    public init() {
        _ = stage.fit(width: Game.maxWidth, height: Game.maxHeight)
        addPlayer()
        addVillagers()
        addMonsters()
        addThings()
        addBuildings()
        addShrines()
        addBridges()
        addNature()
    }

    /// One picture, as opaque ARGB pixels or 0.
    public func picture(_ entry: Int, look: Int, step: Int) -> (width: Int, height: Int, pixels: [UInt32]) {
        let s = entries[entry].draw(look, step)
        return (s.width, s.height, s.pixels.map { $0 == 0 ? 0 : 0xFF00_0000 | Pal.baseRGB[Int($0 & Pal.colorMask)] })
    }

    // MARK: - Adding

    private var group = ""

    private func add(_ name: String, _ code: String, _ sprites: [Sprite]) {
        entries.append(Entry(group: group, name: name, code: code, looks: sprites.count, steps: 1) { look, _ in sprites[look] })
    }

    private func add(_ name: String, _ code: String, _ sprites: [Biome: [Sprite]]) {
        for b in Biome.allCases { if let set = sprites[b] { add(Self.land(b) + " " + name, code + "[." + b.key + "]", set) } }
    }

    private func add(_ name: String, _ code: String, _ sprites: [Biome: Sprite]) {
        for b in Biome.allCases { if let s = sprites[b] { add(Self.land(b) + " " + name, code + "[." + b.key + "]", [s]) } }
    }

    /// An animation, drawn with its foot at the bottom middle of a small canvas.
    private func live(_ name: String, _ code: String, width: Int = 24, height: Int = 26, below: Int = 2, looks: Int = 1, steps: Int,
                      _ draw: @escaping (_ stage: PixelRenderer, _ foot: Vec2, _ look: Int, _ step: Int) -> Void) {
        let g = stage
        entries.append(Entry(group: group, name: name, code: code, looks: looks, steps: steps) { look, step in
            g.canvas.clear()
            g.game.tick = step
            let foot = Vec2(Float(Self.spot), Float(Self.spot))
            draw(g, foot, look, step)
            var s = Sprite(width: width, height: height)
            let left = Self.spot - width / 2, top = Self.spot + below - height
            for y in 0..<height { for x in 0..<width { s[x, y] = g.canvas.pixels[(top + y) * g.canvas.width + left + x] } }
            return s
        })
    }

    private static func land(_ b: Biome) -> String { b == .autumn ? "Cinderwood" : b.name }

    // MARK: - People

    private func hero(_ name: String, _ code: String, size: Int = 26, below: Int = 4, looks: Int = 1, steps: Int,
                      _ pose: @escaping (_ p: inout Player, _ look: Int, _ step: Int) -> Void) {
        live(name, code, width: size, height: size + 4, below: below, looks: looks, steps: steps) { g, foot, look, step in
            g.game.player = Player(pos: foot)
            pose(&g.game.player, look, step)
            g.drawPlayer(0, 0)
        }
    }

    private func addPlayer() {
        group = "Player"
        let ways: [Facing] = [.down, .up, .left, .right]
        hero("Standing", "CharacterArt.hero, legsStand, legsSideStand, ItemArt.lantern", looks: 4, steps: 1) { p, look, _ in p.facing = ways[look] }
        hero("Walking", "CharacterArt.hero, legsStep, legsSideStep", looks: 4, steps: 30) { p, look, step in
            p.facing = ways[look]
            p.moving = true
            p.walk = Float(step) * 0.135
        }
        for (name, damage) in [("Sword swing", 1), ("Sharpened sword swing", 2)] {
            hero(name, "PixelRenderer.drawSword", size: 76, below: 26, looks: 4, steps: 40) { p, look, step in
                p.facing = ways[look]
                p.aim = p.facing.vector
                p.damage = damage
                p.swing = max(0, Player.swingFrames - step)
            }
        }
        hero("Holding the sword back, and the spin", "PixelRenderer.drawSword", size: 92, below: 34, looks: 4, steps: 80) { p, look, step in
            p.facing = ways[look]
            p.aim = p.facing.vector
            p.swingSide = step < 44 ? 1 : -1
            p.charge = step < 44 ? min(Player.chargeFrames, step + 1) : 0
            p.spinning = step >= 44 && step < 44 + Player.spinFrames
            p.swing = p.spinning ? Player.spinFrames - (step - 44) : 0
        }
        hero("Rolling", "PixelRenderer.drawRoll", steps: Player.rollFrames) { p, _, step in
            p.roll = Player.rollFrames - step
            p.rollDir = Vec2(1, 0)
        }
        hero("Holding an ember", "CharacterArt.heroCast", size: 40, looks: 3, steps: 90) { p, look, _ in p.holding = [.autumn, .fen, .snow][look] }
        hero("Drinking a potion", "PixelRenderer.drawDrinking, CharacterArt.heroCast, ItemArt.potion", size: 34, steps: 60) { p, _, step in
            p.drinking = max(0, Player.drinkFrames - step)
        }
        hero("Getting hurt", "Remap.flash, CharacterArt.hero", steps: 40) { p, _, step in p.hurtFlash = max(0, 12 - step) }
    }

    private func addVillagers() {
        group = "Villagers"
        for (role, name, code) in [(NPC.Role.elder, "Elder Maren", "elder"), (.smith, "Toll the smith", "smith"), (.baker, "Bryn the baker", "baker"),
                                   (.child, "Pip the child", "child")] {
            live(name, "CharacterArt." + code + ", villager", steps: 230) { g, foot, _, _ in
                g.game.player.pos = foot + Vec2(500, 0)
                g.drawNPC(NPC(role: role, pos: foot), 0, 0)
            }
        }
        live("Traders: Clover, Sorrel, Nettle, Juniper", "CharacterArt.traders, villager", looks: 4, steps: 230) { g, foot, look, _ in
            g.game.player.pos = foot + Vec2(500, 0)
            g.drawNPC(NPC(role: .trader, pos: foot, land: Biome.allCases[look]), 0, 0)
        }
    }

    // MARK: - Monsters

    private func monster(_ name: String, _ code: String, _ kind: EnemyKind, _ state: EnemyState = .idle, width: Int = 30, height: Int = 34,
                         looks: Int = 1, steps: Int, _ pose: @escaping (_ e: inout Enemy, _ step: Int) -> Void = { _, _ in }) {
        live(name, code, width: width, height: height, looks: looks, steps: steps) { g, foot, look, step in
            var e = Enemy(id: 0, kind: kind, biome: kind == .slime ? Biome.allCases[look] : .meadow, pos: foot)
            e.state = state
            e.age = step
            e.timer = 20
            if kind == .bat { e.z = 8 + sin(Float(step) * 2 * .pi / 60) * 2 }
            pose(&e, step)
            g.drawEnemy(e, 0, 0)
        }
    }

    private func addMonsters() {
        group = "Monsters"
        monster("Slime", "MonsterArt.slime", .slime, looks: 4, steps: 40)
        monster("Slime jumping", "MonsterArt.slime[2]", .slime, .acting, looks: 4, steps: 1) { e, _ in e.z = 8 }
        monster("Big slime", "MonsterArt.bigSlime", .slime, width: 36, looks: 4, steps: 40) { e, _ in e.grow() }
        monster("Big slime jumping", "MonsterArt.bigSlime[2]", .slime, .acting, width: 36, looks: 4, steps: 1) { e, _ in
            e.grow()
            e.z = 8
        }
        monster("Bat", "MonsterArt.bat", .bat, steps: 60)
        monster("Husk", "MonsterArt.husk", .husk, steps: 24)
        monster("Husk casting", "MonsterArt.husk[1]", .husk, .windup, steps: 24)
        monster("Golem", "MonsterArt.golem", .golem, width: 36, height: 40, steps: 24)
        monster("Golem about to charge", "MonsterArt.golem", .golem, .windup, width: 36, height: 40, steps: 4)
        monster("Golem about to strike the ground", "MonsterArt.golemRaised", .golem, .windup, width: 36, height: 40, steps: 4) { e, _ in e.move = 1 }
        monster("Golem dazed", "MonsterArt.golem", .golem, .recovering, width: 36, height: 40, steps: 63)
        monster("Hollow King", "MonsterArt.king", .king, width: 50, height: 60, steps: 1)
        for (b, name) in [(Biome.autumn, "fire"), (.fen, "thorns"), (.snow, "frost")] {
            monster("Hollow King with stolen \(name)", "MonsterArt.king", .king, width: 50, height: 60, steps: 60) { e, step in
                e.power = b
                e.powerAge = step
            }
        }
        live("Hollow King burning up", "ProjectileArt.burning, MonsterArt.king", width: 50, height: 60, steps: 150) { g, foot, _, step in
            let s = ProjectileArt.burning(MonsterArt.king, Float(step) / 150)
            g.canvas.blit(s, Int(foot.x) - s.width / 2, Int(foot.y) - s.height + 1)
        }
        monster("Monster appearing", "Remap(solid:), Canvas.blit(rise:), MonsterArt.husk[0]", .husk, .spawning, steps: 60) { e, step in
            e.timer = max(0, 45 - step)
            if step >= 45 { e.state = .idle }
        }
        monster("Frozen monster", "Remap.frozen, MonsterArt.golem", .golem, width: 36, height: 40, steps: 1) { e, _ in e.frozen = 30 }
    }

    // MARK: - Things

    private func shot(_ name: String, _ code: String, _ draw: @escaping (_ angle: Float, _ age: Int) -> Sprite) {
        let ways: [Float] = [0, .pi / 4, .pi / 2, .pi]
        entries.append(Entry(group: group, name: name, code: code, looks: ways.count, steps: 48) { look, step in draw(ways[look], step) })
    }

    private func addThings() {
        group = "Items and effects"
        live("Glimmer", "ItemArt.coin, coinThin", width: 12, height: 14, steps: 40) { g, foot, _, step in
            var p = Pickup(kind: .coin, pos: foot, vel: .zero)
            p.age = step
            g.drawPickup(p, 0, 0)
        }
        add("Heart: full, half, empty", "ItemArt.heartFull, heartHalf, heartEmpty", [ItemArt.heartFull, ItemArt.heartHalf, ItemArt.heartEmpty])
        add("Ember: Cinder, Thorn, Rime", "ItemArt.ember", [Biome.autumn, .fen, .snow].map { b in
            ItemArt.emberTints[b].map { Scenery.recolor(ItemArt.ember, $0) } ?? ItemArt.ember
        })
        add("Charms", "ItemArt.charms", ItemArt.charms)
        add("Where a charm lies", "ItemArt.secret", [ItemArt.secret])
        add("Healing potion", "ItemArt.potion", [ItemArt.potion])
        add("Dropped purse", "ItemArt.purse", [ItemArt.purse])
        add("Ember not found yet", "ItemArt.emberEmpty", [ItemArt.emberEmpty])
        shot("Husk's fireball", "ProjectileArt.fireball") { ProjectileArt.fireball(angle: $0, age: $1) }
        shot("Bolt that was knocked back", "ProjectileArt.returned") { ProjectileArt.returned(angle: $0, age: $1) }
        shot("King's dark orb", "ProjectileArt.darkOrb") { ProjectileArt.darkOrb(angle: $0, age: $1) }
        shot("Cinder Ember's flame wave", "ProjectileArt.flameWave") { ProjectileArt.flameWave(angle: $0, age: $1, strength: 1) }
        live("Ring of ice", "PixelRenderer.drawFrost", width: 160, height: 160, below: 80, steps: 50) { g, foot, _, step in
            var h = Hazard.ring(foot)
            h.age = step + 3
            g.drawFrost(h, 0, 0)
        }
        live("Thorns out of the ground", "Scenery.gate", width: 24, height: 26, below: 8, steps: 100) { g, foot, _, step in
            var h = Hazard.thorns(foot)
            h.age = step + 12
            g.drawThorns(h, 0, 0)
        }
        live("Embers on the ground", "PixelRenderer.drawEmbers", width: 34, height: 40, below: 14, steps: 120) { g, foot, _, step in
            var h = Hazard.embers(foot)
            h.age = step + 30
            g.drawEmbers(h, 0, 0)
        }
        live("The sun", "ProjectileArt.sun", width: 44, height: 44, below: 22, steps: 120) { g, foot, _, step in
            let s = ProjectileArt.sun(radius: 14, age: step)
            g.canvas.blit(s, Int(foot.x) - s.width / 2, Int(foot.y) - s.height / 2)
        }
        add("Chest: closed, open", "Scenery.chest, chestOpen", [Scenery.chest, Scenery.chestOpen])
        add("Signpost", "Scenery.sign", [Scenery.sign])
    }

    private func addBuildings() {
        group = "Village"
        add("Elder's hall", "Scenery.houses[0]", [Scenery.houses[0].sprite])
        add("Smithy", "Scenery.houses[1]", [Scenery.houses[1].sprite])
        add("Bakery", "Scenery.houses[2]", [Scenery.houses[2].sprite])
        add("Cottage", "Scenery.houses[3]", [Scenery.houses[3].sprite])
        add("Barn", "Scenery.houses[4]", [Scenery.houses[4].sprite])
        add("Traders' huts: meadow, Cinderwood, Mirefen, Rimefell", "Scenery.houses, firstHut", Scenery.houses[Scenery.firstHut...].map { $0.sprite })
        add("Great Lantern", "Scenery.greatLantern", [Scenery.greatLantern])
        live("Path torch", "Scenery.lamp", width: 16, height: 42, looks: 2, steps: 120) { g, foot, look, _ in
            let s = Scenery.lamp, x = Int(foot.x), y = Int(foot.y)
            g.canvas.blit(s, x - s.width / 2, y - s.height)
            if look == 1 { g.flame(x, y - 25, 1, seed: 3) }
        }
        add("Clutter: barrels, crates, hay, jars", "Scenery.clutter", Scenery.clutter)
    }

    private func addShrines() {
        group = "Shrines"
        add("altar", "ShrineArt.altars", ShrineArt.altars)
        live("Brazier", "ShrineArt.brazier", width: 24, height: 34, looks: 2, steps: 120) { g, foot, look, _ in
            let s = ShrineArt.brazier, x = Int(foot.x), y = Int(foot.y)
            g.canvas.blit(s, x - s.width / 2, y - s.height)
            if look == 1 { g.flame(x, y - 13, 2, seed: 3) }
        }
        add("Thorns in the gate", "Scenery.gate", [Scenery.gate])
        for b in [Biome.autumn, .fen, .snow] {
            live(Self.land(b) + " shrine", "ShrineArt.wall, paving, runes", width: 264, height: 290, below: 136, steps: 1) { g, _, _, _ in
                let art = ShrineArt(b), gate = Vec2(0, 1), cx = Self.spot, cy = Self.spot
                let r = Int(Shrine.wallOuter)
                for y in -r..<r { for x in -r..<r where x * x + y * y < (r - 3) * (r - 3) { g.canvas.set(cx + x, cy + y, art.paving(x, y)) } }
                g.paintRunes(b, cx, cy, lit: 4)
                let altar = ShrineArt.altars[b]!
                g.canvas.blit(altar, cx - altar.width / 2, cy + 8 - altar.height)
                for strip in art.wall(gate: gate) { g.canvas.blit(strip.sprite, cx + strip.x, cy + strip.foot - strip.sprite.height) }
            }
        }
    }

    private func addBridges() {
        group = "Bridges"
        for b in Biome.allCases {
            live(Self.land(b) + " bridge", "BridgeArt.deck, edge, bridgePosts, bridgePiles, bridgeRails", width: 76, height: 64, below: 12, steps: 1) { g, foot, _, _ in
                let left = Int(foot.x) - BridgeArt.bay, deep = Bridge.width * tileSize, top = Int(foot.y) - deep, wide = BridgeArt.bay * 2
                for y in 0..<deep { for x in 0..<wide { g.canvas.set(left + x, top + y, BridgeArt.deck(b, x, y, length: wide, at: 0)) } }
                for y in 0..<BridgeArt.edgeRows { for x in 0..<wide { g.canvas.set(left + x, top + deep + y, BridgeArt.edge(b, x, y)) } }
                let post = BridgeArt.bridgePosts[b]!, rail = BridgeArt.bridgeRails[b]!
                for base in [top + 2, top + deep + 1] {
                    for x in [left, left + BridgeArt.bay] { g.canvas.blit(rail, x, base - rail.height) }
                    for k in 0...2 {
                        if base > top + 2 { g.canvas.blit(BridgeArt.bridgePiles[b]!, left + k * BridgeArt.bay - 3, base - 1) }
                        g.canvas.blit(post, left + k * BridgeArt.bay - 3, base - post.height)
                    }
                }
            }
        }
        add("bridge post", "BridgeArt.bridgePosts", BridgeArt.bridgePosts)
        add("bridge pile", "BridgeArt.bridgePiles", BridgeArt.bridgePiles)
        add("bridge rail", "BridgeArt.bridgeRails", BridgeArt.bridgeRails)
        add("bridge rail from above", "BridgeArt.bridgeSideRails", BridgeArt.bridgeSideRails)
    }

    private func addNature() {
        group = "Trees and bushes"
        add("tree", "Scenery.trees", Scenery.trees)
        add("bush", "Scenery.bushes", Scenery.bushes)
        add("Stump", "Scenery.stump", [Scenery.stump])
        group = "Grass and flowers"
        add("tall grass", "Scenery.tallGrass", Scenery.tallGrass)
        add("cut grass", "Scenery.stubble", Scenery.stubble)
        add("Flowers", "Scenery.flowers", Scenery.flowers)
        add("mushrooms", "Scenery.mushrooms", Scenery.mushrooms)
        add("glowing plant", "Scenery.embers", Scenery.embers)
        add("Reeds", "Scenery.reeds", Scenery.reeds)
        add("Lily pads", "Scenery.lilies", Scenery.lilies)
        group = "Stones and ruins"
        add("boulders", "Scenery.rocks", Scenery.rocks)
        add("ground litter", "Scenery.litter.log, litter.fern, litter.pebbles", Scenery.litter)
        add("Ruins", "Scenery.ruins", Scenery.ruins)
        add("Walls of a ruin", "RuinArt.masonry", RuinArt.masonry)
        add("Floor of a ruin", "RuinArt.ruinFloor", RuinArt.ruinFloor)
        add("Plate: bare, pressed", "RuinArt.ruinPlates", RuinArt.ruinPlates)
        add("Stone to push: waiting, in place", "RuinArt.boulder", RuinArt.boulder)
        add("Ice floes", "Scenery.floes", Scenery.floes)
    }
}
