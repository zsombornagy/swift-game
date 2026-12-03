/// What everything that draws the game can see of it, and no more: it can look,
/// but it cannot touch. Whatever two ways of drawing both have to know, such as how
/// brightly a lamp burns at this hour, is worked out here, so that they agree.
protocol GameReader: AnyObject {
    var game: Game { get }
}

extension GameReader {
    // The large ones are lent out, not copied.
    var world: World { _read { yield game.world } }
    var player: Player { _read { yield game.player } }
    var enemies: [Enemy] { _read { yield game.enemies } }
    var projectiles: [Projectile] { _read { yield game.projectiles } }
    var hazards: [Hazard] { _read { yield game.hazards } }
    var pickups: [Pickup] { _read { yield game.pickups } }
    var particles: [Particle] { _read { yield game.particles } }
    var npcs: [NPC] { _read { yield game.npcs } }
    var dialogue: Dialogue? { game.dialogue }
    var phase: Phase { game.phase }
    var phaseTicks: Int { game.phaseTicks }
    var stats: Stats { game.stats }
    var tick: Int { game.tick }
    var camera: Vec2 { game.camera }
    var previousCamera: Vec2 { game.previousCamera }
    var previousPlayerPos: Vec2 { game.previousPlayerPos }
    var timeOfDay: Float { game.timeOfDay }
    var ambient: RGB { game.ambient }
    var gloom: Float { game.gloom }
    var explored: Grid<Bool> { _read { yield game.explored } }
    var banner: (text: String, sub: String, age: Int) { game.banner }
    var heartAge: Int { game.heartAge }
    var giftAge: Int { game.giftAge }
    var giftCount: Int { game.giftCount }
    var giftsInFlight: Int { game.giftsInFlight }
    var droppedCoins: Int { game.droppedCoins }
    var chestCount: Int { game.chestCount }
    var hasSave: Bool { game.hasSave }
    var titleMenu: Game.TitleMenu { game.titleMenu }
    var seed: UInt64 { game.seed }
    var showsQuitKey: Bool { game.showsQuitKey }
    var showsCheats: Bool { game.showsCheats }
    var keys: KeyNames {
        switch game.controls {
        case .keyboard: .keyboard
        case .pad: .pad
        case .touch: .touch
        }
    }
    var activeShrine: Int? { game.activeShrine }
    var wave: Int { game.wave }
    var waveDelay: Int { game.waveDelay }
    var bossActive: Bool { game.bossActive }
    var bossIntro: Int { game.bossIntro }
    var lanternLit: Bool { game.lanternLit }
    var fallenKing: (pos: Vec2, z: Float, power: Biome?) { game.fallenKing }
    var lanternPos: Vec2 { game.lanternPos }
    var dawnReach: Float { game.dawnReach }
    var fallenHeight: Float { game.fallenHeight }
    var sun: (pos: Vec2, ground: Vec2) { game.sun }
    var swingProgress: Float { game.swingProgress }
    var swingAngle: Float { game.swingAngle }
    var restAngle: Float { game.restAngle }
    var interactTarget: Game.Target? { game.interactTarget }
    func found(_ s: Shrine) -> Bool { game.found(s) }

    /// How brightly a path lamp burns. Each is lit at its own moment around dusk.
    func lampLevel(_ p: Prop) -> Float {
        let delay = Float(p.look % 97) / 97 * 0.05
        let dusk = smoothstep(0.70 + delay, 0.708 + delay, clock), dawn = 1 - smoothstep(0.25 + delay, 0.258 + delay, clock)
        return max(dusk, dawn, p.biome == .fen ? 0.8 : 0)
    }

    func flicker(_ seed: Int) -> Float {
        let t = Float(tick), s = Float(seed % 628)
        return 1 + sin(t * 0.13 + s) * 0.025 + sin(t * 0.31 + s * 2.3) * 0.02 + sin(t * 0.57 + s * 0.7) * 0.012
    }

    static func emberLight(_ b: Biome) -> RGB { b == .fen ? Light.moss : b == .snow ? Light.ice : Light.fire }

    func torchLit(_ p: Prop) -> Bool {
        world.shrines.indices.contains { i in
            let s = world.shrines[i]
            return s.center.distance(to: p.tile) < 8 && (s.cleared || activeShrine == i)
        }
    }

    static func shrineColors(_ b: Biome) -> [UInt8] { Pal.ramp(b == .fen ? "GHl" : b == .snow ? "cCi" : "oOy") }

    /// Runes lit so far: two for every wave beaten, all of them once cleansed.
    /// How far a stone still is from where it slides to. `blend` runs from the last step but one (0) to the last (1).
    func slide(_ p: Prop, _ id: Int, blend: Float = 1) -> Vec2 {
        guard p.kind == .boulder else { return .zero }
        for s in world.charms { if let stone = s.puzzle?.stones.first(where: { $0.prop == id }) { return stone.slide(blend) } }
        return .zero
    }

    /// Whether a stone lies on a plate.
    func settled(_ p: Prop) -> Bool { world.charms.contains { $0.puzzle.map { $0.plates.contains(p.tile) && game.pressed(p.tile, $0) } ?? false } }

    /// Where thorns hold a chest shut, as seen from its middle, and how high they are. One has to see what is behind them.
    static var thornsOfChest: [(at: Vec2, high: Float)] { [(Vec2(-12, 6), 1), (Vec2(12, 6), 1), (Vec2(0, 10), 0.5)] }

    func runesLit(_ s: Int) -> Int {
        if world.shrines[s].cleared { return ShrineArt.runes.count }
        guard activeShrine == s else { return 0 }
        return min(ShrineArt.runes.count, 2 * max(0, enemies.isEmpty ? wave : wave - 1))
    }

    /// How far the thorns have grown out of the ground, 0 to 1.
    func thorns(_ s: Int) -> Float {
        guard activeShrine == s else { return 0 }
        return wave > 0 ? 1 : smoothstep(50, 34, Float(waveDelay))
    }

    func thornSpot(_ s: Int, _ k: Int) -> Vec2 {
        let gate = world.shrines[s].gate
        return gate * (Shrine.wallMiddle + (k & 1 == 0 ? 3 : -3)) + gate.perpendicular * (Float(k - 3) * 9)
    }

    static func runeSpot(_ k: Int) -> Vec2 { Vec2(angle: (Float(k) + 0.5) * .pi / 4 - .pi / 2, length: 63.5) }

    /// Villagers look at the player when near, and now and then to one side otherwise.
    func gaze(_ n: NPC) -> Int {
        let to = player.pos - n.pos
        if playerVisible && to.length < 70 { return abs(to.x) < 7 ? 0 : to.x < 0 ? -1 : 1 }
        let mood = Noise(seed: 8080).cell(n.role.rawValue, tick / 100)
        return mood < 0.22 ? -1 : mood > 0.78 ? 1 : 0
    }

    /// The title screen is always at nightfall.
    var clock: Float { phase == .title ? 0.87 : timeOfDay }

    var playerVisible: Bool { phase != .title && phase != .dead }

    /// How far the last heart has swollen, 0 to 1. It beats twice in a row, as the sound does.
    var heartbeat: Float {
        func swell(_ age: Float) -> Float { smoothstep(0, 6, age) * (1 - smoothstep(6, 32, age)) }
        let age = Float(game.beatAge)
        return max(swell(age), swell(age - Float(Sound.secondBeat) * 60 / 1000) * 0.7)
    }

    /// Multiplied into the whole view: the dark behind menus and the red of a hit.
    func filter(dim: Float) -> SIMD4<Float> {
        let f = RGB.mix(RGB(1, 1, 1), RGB(0.14, 0.11, 0.22), dim).simd
        return player.hurtFlash > 4 ? f * SIMD4(1.15, 0.72, 0.72, 1) : f
    }

    /// The sign with the key to press, and the place its pointer ends at: on this spot of the
    /// ground, so many pixels up. Nil if there is nothing to use.
    var prompt: (sign: Sprite, foot: Vec2, height: Float)? {
        guard phase == .playing, let target = interactTarget else { return nil }
        switch target {
        case .npc(let i): return (sign("Talk"), npcs[i].pos, 20)
        case .prop(let id):
            let foot = world.props[id].tile.center + Vec2(0, 8)
            switch world.props[id].kind {
            case .chest: return (sign("Open"), foot, 15)
            case .sign: return (sign("Read"), foot, 13)
            default: return (sign("Examine"), foot, 24)
            }
        }
    }

    /// A box without its corner pixels.
    private static func box(_ c: inout Canvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UInt8) {
        c.rect(x + 1, y, w - 2, h, color)
        c.rect(x, y + 1, w, h - 2, color)
    }

    /// A key of the keyboard, or a round button, seen a little from above. It is 13 pixels high, and 11 wide with one letter.
    func key(_ c: inout Canvas, _ name: String, _ x: Int, _ y: Int) {
        let w = keyWidth(name), round = game.controls != .keyboard
        func cap(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UInt8) {
            guard round else { return Self.box(&c, x, y, w, h, color) }
            for k in 0..<h {
                let edge = min(k, h - 1 - k), inset = edge == 0 ? 3 : edge < 3 ? 2 - edge / 2 : 0
                c.rect(x + inset, y + k, w - 2 * inset, 1, color)
            }
        }
        cap(x, y, w, 13, Pal.ink)
        cap(x + 1, y + 1, w - 2, 11, Pal.index("N"))
        cap(x + 1, y + 1, w - 2, round ? 10 : 9, Pal.white)
        c.text(name, x + (w - Font.width(name)) / 2, y + 2, [Pal.ink], outline: nil)
    }
    func keyWidth(_ name: String) -> Int { max(11, Font.width(name) + 6) }

    /// It glows, so it can be read at night.
    private func sign(_ label: String) -> Sprite {
        let keyed = !keys.talk.isEmpty, w = Font.width(label) + (keyed ? 25 : 14), h = 17
        let x = 0, y = 0
        var canvas = Canvas(width: w, height: h + 3)
        let rim = Pal.index("t"), face = Pal.index("k"), middle = x + w / 2
        canvas.glowing { c in
            Self.box(&c, x, y, w, h, Pal.ink)
            Self.box(&c, x + 1, y + 1, w - 2, h - 2, rim)
            Self.box(&c, x + 2, y + 2, w - 4, h - 4, face)
            // The pointer grows out of the lower edge.
            for k in 0..<4 {
                c.rect(middle - 4 + k, y + h - 1 + k, 9 - 2 * k, 1, Pal.ink)
                if k < 3 { c.rect(middle - 3 + k, y + h - 2 + k, 7 - 2 * k, 1, rim) }
                if k < 2 { c.rect(middle - 2 + k, y + h - 3 + k, 5 - 2 * k, 1, face) }
            }
            if keyed { key(&c, keys.talk, x + 4, y + 2) }
            c.text(label, x + (keyed ? 19 : 7), y + 5, Pal.ramp("WWWJJT"), outline: nil)
        }
        return Sprite(width: canvas.width, height: canvas.height, pixels: canvas.pixels)
    }
}
