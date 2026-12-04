/// Everything that lies over the world: hearts, texts, menus and the map. It does
/// not care how the world beneath it is drawn.
public final class Interface: GameReader {
    public let game: Game
    /// Fed by whoever shows the frames. It is hidden until then.
    public var meter = FrameMeter()
    public var looks = Looks()
    /// Where the pixel art ends, at the top and at the bottom of the view, in game pixels.
    public private(set) var seam: (top: Int, bottom: Int) = (0, 0)
    /// Whether the journey really is kept. Not every browser allows it.
    public var savesItself = true
    /// How much of the edges nobody can see, such as on a phone with round corners, in game pixels.
    public var hidden = (left: 0, right: 0, top: 0)
    var ui = Canvas(width: 0, height: 0)
    /// How far the world is darkened behind a menu, 0 to 1.
    public private(set) var worldDim: Float = 0
    private var mapImage: Sprite?
    /// How much of the red of the last heart each pixel gets: none in the middle, and the most in the corners.
    private var rim: [Float] = []
    private let painter: GroundPainter

    var viewWidth: Int { ui.width }
    var viewHeight: Int { ui.height }

    init(_ game: Game) {
        self.game = game
        painter = GroundPainter(seed: game.seed)
    }

    /// What belongs to the window and not to the journey, for when another one begins.
    public func carryOn(from old: Interface) {
        meter = old.meter
        looks = old.looks
        savesItself = old.savesItself
        hidden = old.hidden
    }

    func resize(width: Int, height: Int) {
        ui = Canvas(width: width, height: height)
        rim = []
    }

    func draw() {
        ui.clear()
        worldDim = 0
        drawSeam()
        switch phase {
        case .title: drawTitle()
        case .kingFalls: break
        case .victory: drawVictory()
        default:
            drawHUD()
            if phase == .dialogue { drawDialogue() }
            if phase == .map { drawMap() }
            if phase == .paused { drawPause() }
            if phase == .dead { drawDeath() }
        }
        drawMeter()
        drawVersion()
    }

    /// As ARGB pixels, or 0 where there is nothing.
    func resolve(into out: inout [UInt32]) {
        for i in ui.pixels.indices {
            let c = Int(ui.pixels[i] & Pal.colorMask)
            out[i] = c == 0 ? 0 : 0xFF00_0000 | Pal.baseRGB[c]
        }
        if game.peril > 0 { drawPeril(into: &out) }
    }

    /// Red closes in from the edges, and swells with every beat of the last heart. Hearts, texts and menus stay clear of it.
    private func drawPeril(into out: inout [UInt32]) {
        let w = viewWidth, h = viewHeight
        if rim.isEmpty {
            rim = [Float](repeating: 0, count: w * h)
            for y in 0..<h {
                for x in 0..<w {
                    let across = (Float(x) + 0.5) / Float(w) * 2 - 1, down = (Float(y) + 0.5) / Float(h) * 2 - 1
                    rim[y * w + x] = smoothstep(0.68, 1.42, Vec2(across, down).length)
                }
            }
        }
        let strength = smoothstep(0, 1, game.peril) * (0.45 + 0.35 * heartbeat) * 255
        for i in out.indices where out[i] == 0 {
            let a = UInt32(rim[i] * strength)
            if a > 0 { out[i] = a << 24 | 0x9A0E1C }
        }
    }

    private static let gold = Pal.ramp("YyyOO")

    /// Where full-screen texts laid out for the smallest view begin in this one.
    var left: Int { (viewWidth - Game.width) / 2 }
    var top: Int { (viewHeight - Game.height) / 2 }

    private func panel(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        ui.rect(x + 1, y, w - 2, h, Pal.ink)
        ui.rect(x, y + 1, w, h - 2, Pal.ink)
        ui.rect(x + 2, y + 1, w - 4, h - 2, Pal.index("B"))
        ui.rect(x + 1, y + 2, w - 2, h - 4, Pal.index("B"))
        ui.rect(x + 2, y + 2, w - 4, h - 4, Pal.ink)
        ui.rect(x + 3, y + 3, w - 6, h - 6, Pal.index("k"))
        for (px, py) in [(x + 2, y + 2), (x + w - 4, y + 2), (x + 2, y + h - 4), (x + w - 4, y + h - 4)] {
            ui.rect(px, py, 2, 2, Pal.index("y"))
        }
    }

    /// Darkens the world layer but not the interface on top of it.
    private func dim(_ amount: Float) { worldDim = amount }

    func drawHUD() {
        // A new heart is not in the row until it lands there.
        let arriving = heartAge < Game.heartLanding, x = hidden.left, y = hidden.top
        for k in 0..<(player.maxHP / 2 - (arriving ? 1 : 0)) {
            let v = player.hp - k * 2
            let pulse = game.onLastHeart && k == 0 && heartbeat > 0.4 ? 1 : 0
            ui.blit(v >= 2 ? ItemArt.heartFull : v == 1 ? ItemArt.heartHalf : ItemArt.heartEmpty, x + 6 + (k % 10) * 10, y + 6 + k / 10 * 10 - pulse)
        }
        ui.blit(ItemArt.coin, x + 7, y + 18)
        ui.text("\(player.coins)", x + 17, y + 18)
        // Like a new heart, a gift is not there until it lands.
        let potions = player.potions - giftsInFlight
        if potions > 0 {
            ui.blit(ItemArt.potion, x + 6, y + 28)
            ui.text("\(potions)", x + 17, y + 31)
            ui.text(keys.potion, x + 27, y + 31, Pal.ramp("N"))
        }
        for (k, b) in [Biome.autumn, .fen, .snow].enumerated() {
            let has = player.embers.contains(b)
            ui.blit(has ? ItemArt.ember : ItemArt.emberEmpty, viewWidth - hidden.right - 48 + k * 14, y + 5, remap: has ? ItemArt.emberTints[b] : nil)
        }
        // Beside the embers, once it has landed there.
        if let c = player.charm, game.charmAge >= Game.heartLanding { ui.blit(ItemArt.charms[c.rawValue], charmSlot.x, charmSlot.y) }
        if let king = enemies.first(where: { $0.kind == .king }) {
            let w = 220, x = (viewWidth - w) / 2, y = viewHeight - 16
            ui.text("The Hollow King", viewWidth / 2, y - 11, Pal.ramp("WSV"), align: .center)
            ui.rect(x - 2, y - 2, w + 4, 9, Pal.ink)
            ui.rect(x - 1, y - 1, w + 2, 7, Pal.index("n"))
            ui.rect(x, y, w, 5, Pal.ink)
            let fill = w * max(0, king.hp) / king.kind.maxHP
            ui.rect(x, y, fill, 5, Pal.index("v"))
            ui.rect(x, y, fill, 2, Pal.index("V"))
        }
        drawNewHeart()
        if let c = player.charm { drawArrival(ItemArt.charms[c.rawValue], age: Float(game.charmAge), from: 0, to: Vec2(Float(charmSlot.x + 5), Float(charmSlot.y + 5))) }
        for k in 0..<giftCount {
            let s = ItemArt.potion, apart = Float(k * 2 - giftCount + 1) * 24
            drawArrival(s, age: Float(giftAge - k * Game.giftGap), from: apart, to: Vec2(Float(x + 6 + s.width / 2), Float(y + 28 + s.height / 2)))
        }
        if banner.age >= 0 && banner.age < 170 && phase == .playing {
            // It settles in from above and leaves the same way.
            let arriving = 1 - smoothstep(0, 18, Float(banner.age)), leaving = smoothstep(145, 170, Float(banner.age))
            let slide = Int(arriving * 12 + leaving * 70)
            ui.text(banner.text, viewWidth / 2, 36 - slide, Self.gold, align: .center, scale: 2)
            if !banner.sub.isEmpty { ui.text(banner.sub, viewWidth / 2, 56 - slide, Pal.ramp("S"), align: .center) }
        }
    }

    private var charmSlot: (x: Int, y: Int) { (viewWidth - hidden.right - 65, hidden.top + 6) }

    private func drawNewHeart() {
        let k = player.maxHP / 2 - 1, s = ItemArt.heartFull
        drawArrival(s, age: Float(heartAge), from: 0, to: Vec2(Float(hidden.left + 6 + k % 10 * 10 + s.width / 2), Float(hidden.top + 6 + k / 10 * 10 + s.height / 2)))
    }

    /// It swells above the player, `side` pixels from the middle, waits a moment, flies to its slot and lands with a burst.
    private func drawArrival(_ s: Sprite, age: Float, from side: Float, to slot: Vec2) {
        let landing = Float(Game.heartLanding)
        guard age >= 0, age < landing + 26 else { return }
        let gold = Pal.ramp("YyO")
        func sparks(_ c: Vec2, _ n: Int, _ radius: Float, _ turn: Float, _ size: Int) {
            for i in 0..<n {
                let p = c + Vec2(angle: turn + Float(i) / Float(n) * 2 * .pi, length: radius)
                let x = Int(p.x.rounded()) - size / 2, y = Int(p.y.rounded()) - size / 2
                // Outlined, or gold would vanish against a sandy path.
                ui.rect(x - 1, y, size + 2, size, Pal.ink)
                ui.rect(x, y - 1, size, size + 2, Pal.ink)
                ui.rect(x, y, size, size, gold[i % 3])
            }
        }
        if age >= landing {
            let t = (age - landing) / 26
            return sparks(slot, 10, 5 + 14 * t * (2 - t), 0.3, t < 0.5 ? 2 : 1)
        }
        let grown = smoothstep(0, 16, age), settled = smoothstep(16, 26, age), flown = smoothstep(52, landing, age)
        let center = Vec2(Float(viewWidth / 2) + side, Float(top + 50))
        let at = center + (slot - center) * flown
        let scale = lerp(grown * 4.8 - settled * 0.8, 1, flown)
        if flown == 0 { sparks(at, 10, 8 + 22 * grown, age * 0.03, 3) } else { sparks(at, 10, 30 * (1 - flown), age * 0.03, 2) }
        let w = Int(Float(s.width) * scale), h = Int(Float(s.height) * scale)
        for y in 0..<h {
            for x in 0..<w {
                let c = s[x * s.width / w, y * s.height / h]
                if c != 0 { ui.set(Int(at.x) - w / 2 + x, Int(at.y) - h / 2 + y, c) }
            }
        }
    }

    /// Frames a second in the corner, and before it the worst of the last few seconds, in orange when that was a hitch.
    func drawMeter() {
        guard meter.current > 0 else { return }
        let y = viewHeight - 7, x = viewWidth - hidden.right - 3
        let w = tiny(String(meter.current), right: x, y, Pal.index("s"))
        _ = tiny(String(meter.low), right: x - w - 4, y, Pal.index(meter.low * 5 < meter.current * 4 ? "O" : "N"))
    }

    /// In the other corner.
    func drawVersion() {
        let text = "v" + version
        _ = tiny(text, right: hidden.left + 3 + Self.tinyWidth(text), viewHeight - 7, Pal.index("N"))
    }

    /// Digits of 3x5 pixels that end at `right`. Returns how wide they are.
    private func tiny(_ text: String, right: Int, _ y: Int, _ c: UInt8) -> Int {
        let w = Self.tinyWidth(text)
        for pass in 0..<2 {
            var left = right - w
            for mark in text.utf8 {
                let (bits, across) = Self.tinyMark(mark)
                for i in 0..<15 where bits >> UInt16(14 - i) & 1 != 0 {
                    let px = left + i % 3, py = y + i / 3
                    if pass == 0 { ui.rect(px - 1, py - 1, 3, 3, Pal.ink) } else { ui.set(px, py, c) }
                }
                left += across + 1
            }
        }
        return w
    }
    private static func tinyWidth(_ text: String) -> Int { text.utf8.reduce(-1) { $0 + tinyMark($1).width + 1 } }
    /// Row by row, the top left pixel in the highest bit. A dot only takes up the first column.
    private static func tinyMark(_ c: UInt8) -> (bits: UInt16, width: Int) {
        switch c {
        case 48...57: (tinyDigits[Int(c) - 48], 3)
        case 46: (0b000_000_000_000_100, 1)
        default: (0b000_101_101_101_010, 3)  // v
        }
    }
    private static let tinyDigits: [UInt16] = [
        0b111_101_101_101_111, 0b010_110_010_010_111, 0b111_001_111_100_111, 0b111_001_011_001_111, 0b101_101_111_001_001,
        0b111_100_111_001_111, 0b111_100_111_101_111, 0b111_001_001_010_010, 0b111_101_111_101_111, 0b111_101_111_001_111,
    ]

    func drawDialogue() {
        guard let d = dialogue else { return }
        let w = 320, h = 60, x = (viewWidth - w) / 2, y = viewHeight - h - 8
        panel(x, y, w, h)
        let nw = Font.width(d.speaker) + 14
        panel(x + 8, y - 9, nw, 16)
        ui.text(d.speaker, x + 15, y - 5, Self.gold, outline: nil)
        // With another name for a key, the text may be longer than the game thinks.
        var budget = d.shown < d.pages[d.page].count ? d.shown : .max / 2
        for (k, line) in Font.wrap(keys.fill(d.pages[d.page]), width: w - 26).enumerated() {
            ui.text(String(line.prefix(max(0, budget))), x + 13, y + 11 + k * 11, [Pal.white], outline: nil)
            budget -= line.count + 1
        }
        if case .wear(let c)? = d.offer {
            // What this is about, large.
            let s = ItemArt.charms[c.rawValue], cx = viewWidth / 2 - 23, cy = y - 62
            panel(cx, cy, 46, 46)
            for py in 0..<33 { for px in 0..<33 { if s[px / 3, py / 3] != 0 { ui.set(cx + 7 + px, cy + 7 + py, s[px / 3, py / 3]) } } }
        }
        guard d.shown >= d.pages[d.page].count else { return }
        if game.offersCharms { drawWardrobe() }
        if offers && game.controls == .touch {
            for (box, word) in [(answers.yes, "Yes"), (answers.no, "No")] {
                panel(box.x, box.y, box.w, box.h)
                ui.text(word, box.x + box.w / 2, box.y + 8, Pal.ramp("y"), outline: nil, align: .center)
            }
        } else if offers {
            ui.text(keys.answers, x + w - 12, y + h - 14, Pal.ramp("y"), outline: nil, align: .right)
        } else {
            let bob = Int((sin(Float(tick) * 0.08) * 1.2).rounded())
            for k in 0..<4 { ui.rect(x + w - 17 + k, y + h - 12 + k + bob, 8 - 2 * k, 1, Pal.index("y")) }
        }
    }

    private func drawWardrobe() {
        let r = wardrobeRow(0)
        panel(r.x - 6, r.y - 5, r.w + 12, game.wardrobe.charms.count * r.h + 10)
        for (k, c) in game.wardrobe.charms.enumerated() {
            let r = wardrobeRow(k), chosen = k == game.wardrobe.choice
            if chosen { ui.rect(r.x, r.y, r.w, r.h, Pal.index("n")) }
            if let c { ui.blit(ItemArt.charms[c.rawValue], r.x + 4, r.y + 2) }
            ui.text(c?.name ?? "No charm", r.x + 21, r.y + 4, Pal.ramp(chosen ? "YyO" : "S"), outline: nil)
            if c == player.charm { ui.text("worn", r.x + r.w - 4, r.y + 4, Pal.ramp("l"), outline: nil, align: .right) }
        }
    }

    /// The line between the two looks.
    private func drawSeam() {
        let lean = viewHeight / 4, out = Float(lean / 2 + 4)
        let middle = Int(lerp(-out, Float(viewWidth) + out, looks.share).rounded())
        seam = (middle + lean / 2, middle - lean / 2)
        guard looks.shows.pixels, looks.shows.triangles else { return }
        for y in 0..<viewHeight {
            let x = seamAt(y)
            ui.rect(x - 2, y, 4, 1, Pal.ink)
            ui.rect(x - 1, y, 2, 1, Pal.index("T"))
        }
    }
    func seamAt(_ y: Int) -> Int { seam.top + (seam.bottom - seam.top) * y / max(1, viewHeight) }

    /// Their names on both sides of the seam, and between them the key that changes it.
    private func drawLooks() {
        guard looks.both else { return }
        let y = top + 110, x = seamAt(y)
        let w = keyWidth(keys.look)
        key(&ui, keys.look, x - w / 2, y - 3)
        ui.text("Pixel art", x - w / 2 - 6, y, Pal.ramp(looks.lowPoly ? "s" : "YyO"), align: .right)
        ui.text("Low-poly 3D", x + w / 2 + 7, y, Pal.ramp(looks.lowPoly ? "YyO" : "s"))
    }

    func drawTitle() {
        ui.text("EMBERWICK", viewWidth / 2 + 2, top + 35, [Pal.index("r")], align: .center, scale: 5)
        ui.text("EMBERWICK", viewWidth / 2, top + 32, Pal.ramp("WYyyOOoR"), align: .center, scale: 5)
        ui.text("The nights are getting longer", viewWidth / 2, top + 76, Pal.ramp("S"), align: .center)
        if hasSave { drawTitleMenu() } else { ui.text(keys.begin, viewWidth / 2, top + 162, Pal.ramp("YyO"), align: .center) }
        drawLooks()
        ui.text(keys.summary, viewWidth / 2, top + 181, Pal.ramp("s"), align: .center)
        if savesItself {
            ui.text("Your journey saves itself. Close the \(place) whenever you like.", viewWidth / 2, top + 205, Pal.ramp("l"), align: .center)
        }
        let journey = hasSave ? ", \(player.embers.count) of 3 embers, \(Self.time(stats.ticks))" : ""
        ui.text("Island \(seed)" + journey, viewWidth / 2, top + 191, Pal.ramp(hasSave ? "s" : "N"), align: .center)
        let theme = Theme.current
        if !theme.name.isEmpty {
            ui.text(theme.name + (theme.author.isEmpty ? "" : " by " + theme.author), viewWidth / 2, top + 90, Pal.ramp("y"), align: .center)
        }
    }

    /// What there is to close.
    #if os(iOS)
    private let place = "game"
    #else
    private var place: String { showsQuitKey ? "game" : "page" }
    #endif

    private func drawTitleMenu() {
        if titleMenu.asking { ui.text("This gives up your journey on island \(seed) for good.", viewWidth / 2, top + 136, align: .center) }
        for (k, choice) in titleMenu.choices.enumerated() {
            let y = top + 152 + k * 14, chosen = k == titleMenu.choice
            ui.text(choice, viewWidth / 2, y, Pal.ramp(chosen ? "YyO" : "S"), align: .center)
            if chosen { ui.blit(ItemArt.lantern, viewWidth / 2 - Font.width(choice) / 2 - 13, y) }
        }
    }

    func drawPause() {
        dim(0.6)
        ui.text("Paused", viewWidth / 2, top + 32, Self.gold, align: .center, scale: 3)
        var rows = keys.all
        if showsQuitKey { rows.append(("Cmd+Q", "Quit")) }
        // Two columns when there are cheats to list as well.
        let middle = left + (showsCheats ? 84 : 176)
        for (k, r) in rows.enumerated() {
            ui.text(r.0, middle, top + 80 + k * 13, Pal.ramp("y"), align: .right)
            ui.text(r.1, middle + 14, top + 80 + k * 13)
        }
        if savesItself {
            // Nobody wakes in the middle of a fight; see `Save.swift`.
            let fighting = activeShrine != nil || bossActive
            ui.text(fighting ? "Your journey is saved, but this fight would start over." : "Your journey is saved. You can close the \(place) and continue later.",
                    viewWidth / 2, top + 62, Pal.ramp("l"), align: .center)
        }
        guard showsCheats else { return }
        for (k, c) in (Cheat.allCases.dropFirst() + [.invincible]).enumerated() {
            ui.text("\(c.rawValue)", left + 252, top + 80 + k * 13, Pal.ramp("V"), align: .right)
            ui.text(c.label, left + 260, top + 80 + k * 13)
        }
    }

    func drawDeath() {
        dim(min(0.85, Float(phaseTicks) / 70))
        guard phaseTicks > 30 else { return }
        ui.text("Your light went out", viewWidth / 2, top + 80, Pal.ramp("WPR"), align: .center, scale: 2)
        if droppedCoins > 0 { ui.text("You dropped \(droppedCoins) glimmers", viewWidth / 2, top + 100, Self.gold, align: .center) }
        if phaseTicks > 70 { ui.text(keys.go + " to rekindle it", viewWidth / 2, top + 116, Pal.ramp("S"), align: .center) }
    }

    func drawVictory() {
        guard phaseTicks > 120 else { return }
        ui.text("Dawn returns", viewWidth / 2, top + 24, Pal.ramp("WYyO"), align: .center, scale: 3)
        guard phaseTicks > 200 else { return }
        let rows = [("Time", Self.time(stats.king ?? stats.ticks)), ("Foes felled", "\(stats.kills)"), ("Lights out", "\(stats.deaths)"),
                    ("Chests", "\(stats.chests) of \(chestCount)"), ("Grass cut", "\(stats.grassCut)")]
        panel(left + 118, top + 132, 148, 76)
        for (k, r) in rows.enumerated() {
            ui.text(r.0, left + 130, top + 142 + k * 12, Pal.ramp("y"), outline: nil)
            ui.text(r.1, left + 254, top + 142 + k * 12, [Pal.white], outline: nil, align: .right)
        }
        if phaseTicks > 260 {
            ui.text(keys.go + " to keep exploring", viewWidth / 2, top + 120, Pal.ramp("YyO"), align: .center)
        }
    }

    /// Minutes and seconds, and hours if there are any.
    static func time(_ ticks: Int) -> String {
        func two(_ n: Int) -> String { (n < 10 ? "0" : "") + String(n) }
        let s = ticks / 60, m = s / 60
        return m < 60 ? String(m) + ":" + two(s % 60) : String(m / 60) + ":" + two(m % 60) + ":" + two(s % 60)
    }

    // MARK: - Map

    func drawMap() {
        dim(0.8)
        let size = Self.mapSize, x0 = (viewWidth - size) / 2 - 50, y0 = (viewHeight - size) / 2
        let image: Sprite
        if let mapImage { image = mapImage } else { image = makeMap(size); mapImage = image }
        ui.rect(x0 - 5, y0 - 5, size + 10, size + 10, Pal.ink)
        ui.rect(x0 - 4, y0 - 4, size + 8, size + 8, Pal.index("B"))
        ui.rect(x0 - 2, y0 - 2, size + 4, size + 4, Pal.ink)
        ui.blit(image, x0, y0)
        drawFog(size, x0, y0)
        func spot(_ t: Tile) -> (Int, Int) { (x0 + t.x * size / world.size, y0 + t.y * size / world.size) }
        for s in world.shrines where found(s) {
            let (x, y) = spot(s.center)
            ui.blit(s.cleared ? ItemArt.emberEmpty : ItemArt.ember, x - 6, y - 8, remap: s.cleared ? nil : ItemArt.emberTints[s.biome])
        }
        for hut in world.huts where explored[hut] {
            let (x, y) = spot(hut)
            ui.blit(ItemArt.potion, x - 4, y - 8)
        }
        for s in world.charms where explored[s.tile] && !player.charms.contains(s.charm) {
            let (x, y) = spot(s.tile)
            ui.blit(ItemArt.secret, x - 4, y - 5)
        }
        for p in pickups where p.lasts && !p.isEmber {
            let (x, y) = spot(Tile(p.pos))
            ui.blit(ItemArt.purse, x - 5, y - 8)
        }
        let (vx, vy) = spot(world.village)
        ui.blit(ItemArt.lantern, vx - 2, vy - 4)
        let (px, py) = spot(Tile(player.pos))
        ui.disc(px, py, 2, Pal.ink)
        ui.disc(px, py, 1, Pal.white)
        let tx = x0 + size + 16
        ui.text("Emberwick", tx, y0, Self.gold, scale: 2)
        var y = y0 + 21
        for s in world.shrines {
            ui.text(s.biome.name, tx, y)
            let state = s.cleared ? stats.shrines[s.biome].map { "Cleansed at " + Self.time($0) } ?? "Cleansed" : found(s) ? "Ember waits" : "Not found yet"
            ui.text(state, tx, y + 10, Pal.ramp(s.cleared ? "H" : found(s) ? "O" : "N"))
            y += 21
        }
        if let king = stats.king { ui.text("Dawn came at " + Self.time(king), tx, y, Pal.ramp("y")) }
        y += 9
        for (name, value) in [("Time", Self.time(stats.ticks)), ("Foes felled", "\(stats.kills)"), ("Lights out", "\(stats.deaths)"),
                              ("Hearts lost", "\(stats.damageTaken / 2)"), ("Potions drunk", "\(stats.potions)"),
                              ("Glimmers found", "\(stats.earned)"), ("Chests", "\(stats.chests) of \(chestCount)"),
                              ("Charms", "\(player.charms.count) of \(world.charms.count)")] {
            ui.text(name, tx, y, Pal.ramp("s"))
            ui.text(value, tx + 122, y, align: .right)
            y += 10
        }
        ui.text(keys.closeMap, tx, y0 + size - 7, Pal.ramp("s"))
    }

    /// Covers whatever the player has not seen yet.
    private func drawFog(_ size: Int, _ x0: Int, _ y0: Int) {
        let edge = Pal.index("N"), fog = Self.fog
        func seen(_ x: Int, _ y: Int) -> Bool {
            let t = Tile(x * world.size / size, y * world.size / size)
            return x >= 0 && y >= 0 && explored.contains(t) && explored[t]
        }
        for y in 0..<size {
            for x in 0..<size where !seen(x, y) {
                let rim = seen(x - 1, y) || seen(x + 1, y) || seen(x, y - 1) || seen(x, y + 1)
                ui.set(x0 + x, y0 + y, rim ? edge : fog[x, y])
            }
        }
    }
    private static let mapSize = 184
    /// Dark, with a few long wisps.
    private static let fog: Sprite = {
        var s = Sprite(width: mapSize, height: mapSize)
        let noise = Noise(seed: 88), dark = Pal.index("k"), wisp = Pal.index("n")
        for y in 0..<mapSize {
            for x in 0..<mapSize { s[x, y] = noise.fbm(Float(x) * 0.03, Float(y) * 0.11) > 0.635 ? wisp : dark }
        }
        return s
    }()

    private func makeMap(_ size: Int) -> Sprite {
        var s = Sprite(width: size, height: size)
        let colors = Pal.ramp("0tHAqXTNb"), trees = Pal.ramp("GoMh")
        let extent = world.size * tileSize
        for y in 0..<size {
            for x in 0..<size {
                let wx = x * extent / size, wy = y * extent / size
                let g = painter.kind(world, wx, wy)
                var c = colors[Int(g.rawValue)]
                let t = Tile(wx / tileSize, wy / tileSize)
                if let id = world.prop(t) {
                    switch world.props[id].kind {
                    case .tree: c = trees[world.props[id].biome.rawValue]
                    case .wall: c = Pal.index("n")
                    case .house: c = Pal.index("R")
                    default: break
                    }
                }
                if g == .water && painter.kind(world, wx, wy - extent / size) != .water { c = Pal.index("1") }
                s[x, y] = c
            }
        }
        return s
    }
}
