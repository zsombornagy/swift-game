extension Game {
    var whetstonePrice: Int { price(40) }
    static let cakeLimit = 2
    /// The second cake costs twice the first.
    var cakePrice: Int { price(25) * (player.cakes + 1) }
    var potionPrice: Int { price(12) }
    private func price(_ base: Float) -> Int { Int((base * world.plan.prices / 5).rounded()) * 5 }

    func say(_ speaker: String, _ pages: [String], offer: Dialogue.Offer? = nil, news: (text: String, sub: String)? = nil) {
        dialogue = Dialogue(speaker: speaker, pages: pages, offer: offer, news: news)
        enter(.dialogue)
    }

    var heartNews: (text: String, sub: String) { ("+1 heart", player.charm == .glassHeart ? "Your Glass Heart holds \(player.maxHP / 2)" : "You now have \(player.maxHP / 2)") }

    func updateDialogue(_ input: Input) {
        guard var d = dialogue else { return enter(.playing) }
        let way = input.move.y > 0.5 ? 1 : input.move.y < -0.5 ? -1 : 0, turned = way != titleWay
        titleWay = way
        let length = d.pages[d.page].count
        if d.shown < length {
            d.shown += 1
            if d.shown % 3 == 0 { play(.talk) }
        }
        let yes = !pressed.isDisjoint(with: [.interact, .confirm, .attack])
        let no = !pressed.isDisjoint(with: [.roll, .pause])
        if offersCharms, d.shown >= length, turned, way != 0, !yes, !no { return chooseCharm(wardrobe.choice + way) }
        if yes || no {
            if d.shown < length {
                d.shown = length
            } else if d.page + 1 < d.pages.count {
                d.page += 1
                d.shown = 0
                if d.page == d.pages.count - 1, d.gift > 0 {
                    receive(potions: d.gift)
                    d.gift = 0
                }
            } else {
                dialogue = nil
                enter(.playing)
                // The press that closed the box must not also swing the sword.
                player.attackBuffer = 0
                if let news = d.news {
                    showBanner(news.text, news.sub)
                    // A heart still on its way goes first.
                    banner.age = min(0, heartAge - Self.heartLanding)
                }
                if let offer = d.offer {
                    if yes { accept(offer, from: d.speaker) } else { decline(offer) }
                }
                return
            }
        }
        dialogue = d
    }

    private func receive(potions n: Int) {
        giftCount = min(n, Player.potionLimit - player.potions)
        giftAge = 0
        player.potions += giftCount
        play(.flask)
    }

    private func accept(_ offer: Dialogue.Offer, from seller: String) {
        switch offer {
        case .whetstone:
            guard player.coins >= whetstonePrice else { return say("Toll the Smith", ["Come back with a heavier purse."]) }
            player.coins -= whetstonePrice
            player.damage = 2
            play(.fanfare)
            say("Toll the Smith", ["There. It'll cut moonlight now."], news: ("Sword sharpened", "It does double damage"))
        case .heartCake:
            guard player.coins >= cakePrice else { return say("Bryn", ["Oh, love. You can't afford the flour."]) }
            player.coins -= cakePrice
            player.cakes += 1
            gainHeart()
            play(.fanfare)
            say("Bryn", ["Eat up. You'll feel twice as brave."], news: heartNews)
        case .potion:
            guard player.coins >= potionPrice else { return say(seller, ["No glimmers, no flask. Herbs don't pick themselves."]) }
            player.coins -= potionPrice
            player.potions += 1
            play(.flask)
            let line = "There. Drink it with Q, somewhere quiet. One good knock and you'll be wearing it."
            if player.potions >= Player.potionLimit { return say(seller, [line, "That's all your belt will hold."]) }
            if player.coins < potionPrice { return say(seller, [line]) }
            say(seller, [player.potions == 1 ? line : "You have \(player.potions) now.",
                           "Another, for \(potionPrice) glimmers?"], offer: .potion)
        case .lightLantern: beginBoss()
        case .wear(let charm): wear(charm)
        case .sendHome(let k): sendHome(k)
        case .charms: wear(wardrobe.charms[wardrobe.choice])
        }
    }

    private func decline(_ offer: Dialogue.Offer) {
        switch offer {
        // Whoever is not ready yet may want to change first.
        case .lightLantern: if !player.charms.isEmpty { askForCharm() }
        case .wear(let charm): showBanner(charm.name, "It waits at the Great Lantern")
        case .whetstone, .heartCake, .potion, .charms, .sendHome: break
        }
    }

    /// Where the nearest charm is that has not been found yet.
    private var charmRumor: String {
        let home = world.village
        guard let site = world.charms.filter({ !player.charms.contains($0.charm) }).min(by: { $0.tile.distance(to: home) < $1.tile.distance(to: home) }) else {
            return "You found all the charms? Can I wear the Feather? Just once? Just until supper?"
        }
        let way = WorldGenerator.compass((site.tile.center - home.center).normalized)
        if site.puzzle != nil { return "There's an old ruin \(way) of here, off the path. The stones in it move! I pushed one. It went clunk!" }
        let land = ["in the meadow", "in the Cinderwood", "in Mirefen", "up on Rimefell"][world.biome(site.tile).rawValue]
        return "There's a ring of stones \(land), \(way) of here. There's a chest in the middle, and nobody near it. Nobody you can see!"
    }

    /// Where the nearest hut is that has not been found yet.
    private var hutRumor: String {
        let home = world.village
        let hidden = world.huts.filter { !explored[$0] }
        guard let hut = hidden.min(by: { $0.distance(to: home) < $1.distance(to: home) }) else {
            return "You found all the potion sellers? All of them? I only ever saw the smoke!"
        }
        let land = ["out in the meadow", "in the Cinderwood", "in Mirefen", "up on Rimefell"][world.biome(hut).rawValue]
        let way = WorldGenerator.compass((hut.center - home.center).normalized)
        return "Somebody lives \(land), \(way) of here, nowhere near the path. I saw the smoke! Mum says they sell potions."
    }

    func talk(to i: Int) {
        let n = npcs[i]
        npcs[i].talks += 1
        let found = player.embers.count
        switch n.role {
        case .elder:
            if lanternLit {
                say(n.name, ["Look at that sky. I had forgotten mornings were this colour. Thank you, lantern-bearer."])
            } else if found == 3 {
                say(n.name, ["You have all three. I had stopped letting myself hope.",
                             "Set them in the Great Lantern. But know this: the one who put it out will come to stop you."])
            } else if n.talks == 0 {
                say(n.name, ["So the lantern-bearer wakes at last. Look up. The Great Lantern is cold, and each night runs longer than the last.",
                             "Its three embers were carried off to the old shrines: in the Cinderwood, in Mirefen, and up on Rimefell.",
                             "Bring them home. Follow the paths, and read the signposts if you lose your way.",
                             "And take these two flasks, the last I have. @ to drink, when it hurts and nothing is close enough to knock it from your hands."])
                dialogue?.gift = 2
            } else {
                say(n.name, [found == 0 ? "Three shrines, three embers. The paths all start here at the lantern."
                    : "\(found) of 3 already! I can feel the dark loosening its grip."])
            }
        case .smith:
            if player.damage > 1 {
                say(n.name, ["That edge will outlive us both. Hold it back until it glows, then let go, and it goes all the way round.",
                             "Swing just as a bolt reaches you, and it flies back to whoever threw it."])
            } else {
                say(n.name, ["A blunt sword is just a rude stick. I can put a proper edge on it.",
                             "Until then, hold it back for a moment before you let go. Even a stick hurts when it goes all the way round.",
                             "Double your sword's damage for \(whetstonePrice) glimmers?"], offer: .whetstone)
            }
        case .baker:
            if player.cakes >= Self.cakeLimit { return say(n.name, ["You've cleaned me out, love! Go and save the world on a full stomach."]) }
            say(n.name, ["Ember cake! Puts heart in you. I mean that literally.",
                         "One more heart, for good, for \(cakePrice) glimmers?"], offer: .heartCake)
        case .trader:
            let first = ["A visitor! The village is so close, and still nobody ever looks behind the trees.",
                         "Careful where you step. What hops about out there leaves embers behind. A good swing puts them out.",
                         "Oh! Nobody finds this place. Mind the fat slimes out there. There are two of them in each.",
                         "Shut the door! Oh, you're outside. So am I. Cold, isn't it?"]
            let again = ["Back so soon? I'll put the kettle on.", "Still in one piece, I see. Mostly.",
                         "You again. Mind the toadstools.", "You came back! In this weather!"]
            let hello = (n.talks == 0 ? first : again)[n.land.rawValue]
            if player.potions >= Player.potionLimit { return say(n.name, [hello, "Your belt is full. Come back when you've bled a bit."]) }
            say(n.name, [hello, "I brew. The red ones close wounds: three hearts a flask.",
                         "One for \(potionPrice) glimmers?"], offer: .potion)
        case .child:
            let lines = ["Stone golems can't turn when they charge. I saw one run into a wall! It just sat there! Hit it then, it cracks!",
                         charmRumor,
                         hutRumor,
                         "If you roll at just the right time nothing can touch you. Not even the ice that golems knock out of the ground on Rimefell! I practise on the chickens.",
                         "I bet there's treasure off the path. There's always treasure off the path.",
                         "Long grass is full of glimmers. Mum says don't cut it. You could cut it."]
            say(n.name, [lines[n.talks % lines.count]])
        }
    }
}
