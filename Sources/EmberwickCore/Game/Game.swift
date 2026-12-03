public enum Phase: Sendable { case title, playing, dialogue, map, paused, dead, kingFalls, victory }

public struct Stats: Sendable {
    public var ticks = 0
    public var kills = 0
    public var deaths = 0
    public var damageTaken = 0
    public var grassCut = 0
    public var chests = 0
    public var potions = 0
    /// Glimmers found, whatever became of them.
    public var earned = 0
    /// At how many `ticks` each shrine was cleansed, and the king beaten.
    var shrines: [Biome: Int] = [:]
    var king: Int?
}

/// The whole simulation. Advances in fixed 1/60 s steps and is deterministic:
/// the same seed and inputs always produce the same game.
///
/// It knows nothing about how it is drawn. `PixelRenderer` and `LowPolyRenderer`
/// only read it, through `GameReader`.
public final class Game {
    /// The smallest view, in game pixels. Bigger windows may show more; see `PixelRenderer.fit`.
    public static let width = 384
    public static let height = 216
    /// The largest view. Beyond it, odd window shapes do get a border. Monsters arrive outside of it.
    public static let maxWidth = 640, maxHeight = 360

    public internal(set) var phase = Phase.title
    public internal(set) var stats = Stats()
    public internal(set) var tick = 0
    /// Sounds requested since the platform layer last asked.
    public internal(set) var soundQueue: [Sound] = []
    public let seed: UInt64
    /// Browsers have no quit key, so the pause screen leaves it out there.
    public var showsQuitKey = true
    /// Whether the pause screen lists the cheat keys.
    public var showsCheats = false
    public enum Controls: Int32, Sendable { case keyboard, pad, touch }
    /// What the player touched last, so that the texts name the right buttons. Only for drawing.
    public var controls = Controls.keyboard
    var invincible = false

    var world: World
    var rng: RNG
    var player: Player
    var enemies: [Enemy] = []
    var projectiles: [Projectile] = []
    var hazards: [Hazard] = []
    var pickups: [Pickup] = []
    var particles: [Particle] = []
    var npcs: [NPC] = []
    var dialogue: Dialogue?
    var nextEnemyID = 1

    var previousHeld: Buttons = []
    var pressed: Buttons = []

    var camera: Vec2
    var cameraVelocity = Vec2.zero
    /// Where things were one step ago, so the display can blend between steps.
    var previousCamera = Vec2.zero
    var previousPlayerPos = Vec2.zero
    /// A blow that lands holds everyone still for a few steps, and the next ones do not until a little later.
    var hitStop = 0, hitStopRest = 0
    var phaseTicks = 0

    /// 0..<1; 0.5 is noon, 0 is midnight.
    var timeOfDay: Float = 0.36
    var ambient = RGB(1, 1, 1)
    /// How much of the sky is shut out here, 0 to 1. Only affects how things look.
    var gloom: Float = 0
    /// How much of the last heart's red lies around the view, 0 to 1, and the steps since that heart last beat. Both only
    /// affect how things look and sound.
    var peril: Float = 0
    var beatAge = 10_000
    var lastBiome = Biome.meadow
    /// The land whose song plays, and for how long the player has been in another.
    private var songLand = Biome.meadow, songLandAge = 0
    static let songPatience = 240
    /// What the map shows, and where the player last looked around.
    var explored: Grid<Bool>
    var exploredFrom: Tile?
    /// What the last death cost.
    var droppedCoins = 0
    var banner = (text: "", sub: "", age: 10_000)
    /// Steps since the last new heart, which flies to its place before it counts as landed.
    var heartAge = 10_000
    /// On the whole island, opened or not.
    let chestCount: Int

    /// Whether this is a journey that was saved, which the title screen offers to continue.
    public internal(set) var hasSave = false
    /// Set when the player chose to give it up. Whoever runs the game then starts another one and calls `begin`.
    public internal(set) var wantsNewGame = false
    var titleMenu = TitleMenu()
    /// Up or down, while it is held.
    var titleWay = 0
    var savedAt = 0
    var savedPhase = Phase.title
    let layout: Int
    static let heartLanding = 84
    /// The same for potions that were a gift. They set off one after the other.
    var giftAge = 10_000, giftCount = 0
    static let giftGap = 14
    /// How many of them are still on their way to the belt.
    var giftsInFlight: Int { (0..<giftCount).count { giftAge < Self.heartLanding + $0 * Self.giftGap } }

    /// Shrine fight in progress.
    var activeShrine: Int?
    var wave = 0
    var waveDelay = 0
    /// The charm whose guards are being fought.
    var activeSite: Int?
    /// What can be worn, while that is being decided at the lantern.
    var wardrobe: (charms: [Charm?], choice: Int) = ([nil], 0)
    /// Steps since a charm was put on, which flies to its place first.
    var charmAge = 10_000

    var bossActive = false
    var bossIntro = 0
    var lanternLit = false
    /// Where the king was struck down, and how high he hovered.
    var fallenKing = (pos: Vec2.zero, z: Float(0), power: Biome?.none)
    /// It is still the midnight he brought with him.
    var bossNight = false

    /// `size` is the width of the map in tiles, sea included. Nil is the usual size.
    public init(seed: UInt64, size: Int? = nil) {
        self.seed = seed
        world = World(seed: seed, size: size ?? World.standardSize)
        explored = Grid(size: world.size, repeating: false)
        layout = Self.layout(of: world)
        chestCount = world.props.count { $0.kind == .chest && $0.variant == 0 }
        rng = RNG(seed: seed ^ 0x5EED)
        player = Player(pos: .zero)
        camera = .zero
        player.pos = villageRespawn
        camera = cameraTarget
        previousCamera = camera
        previousPlayerPos = player.pos
        npcs = world.npcTiles.enumerated().map {
            NPC(role: NPC.Role(rawValue: $0.offset) ?? .trader, pos: $0.element.center + Vec2(0, 5), land: world.biome($0.element))
        }
        exploreHome()
    }

    var villageRespawn: Vec2 { world.village.center + Vec2(0, 30) }
    var lanternPos: Vec2 { world.village.center + Vec2(0, 6) }

    // MARK: - Frame

    public func update(_ input: Input) {
        tick += 1
        phaseTicks += 1
        previousCamera = camera
        previousPlayerPos = player.pos
        defer { updateCamera() }
        pressed = input.held.subtracting(previousHeld)
        previousHeld = input.held
        banner.age += 1
        heartAge += 1
        charmAge += 1
        if heartAge == Self.heartLanding { play(.heal) }
        let flying = giftsInFlight
        giftAge += 1
        if giftsInFlight < flying { play(.flask) }
        updatePeril()

        switch phase {
        case .title:
            updateAmbient()
            if hasSave {
                updateTitleMenu(input)
            } else if phaseTicks > 20, !pressed.isDisjoint(with: [.attack, .confirm, .interact]) {
                begin()
            }
        case .playing:
            if pressed.contains(.pause) { enter(.paused); play(.blip); return }
            if pressed.contains(.map) { enter(.map); play(.blip); return }
            stats.ticks += 1
            if hitStop > 0 {
                hitStop -= 1
                // Coins and sparks fly on. If they froze as well, it would look like the game had hung.
                updateParticles()
                updatePickups()
                return
            }
            if hitStopRest > 0 { hitStopRest -= 1 }
            step(input)
        case .dialogue:
            updateDialogue(input)
        case .map:
            if !pressed.isDisjoint(with: [.map, .pause, .roll, .confirm]) { enter(.playing); play(.blip) }
        case .paused:
            if !pressed.isDisjoint(with: [.pause, .confirm]) { enter(.playing); play(.blip) }
        case .dead:
            updateParticles()
            if phaseTicks > 70, !pressed.isDisjoint(with: [.attack, .confirm, .interact]) { respawn() }
        case .kingFalls:
            updateKingFalls()
        case .victory:
            updateVictory()
            if phaseTicks > 260, !pressed.isDisjoint(with: [.confirm, .interact]) { enter(.playing); play(.confirm) }
        }
    }

    private func step(_ input: Input) {
        timeOfDay += 1 / (60 * 300)
        if timeOfDay >= 1 { timeOfDay -= 1 }
        if bossActive { timeOfDay = 0 }

        updatePlayer(input)
        explore()
        updateSpawns()
        updateEnemies()
        updateHazards()
        updateProjectiles()
        updatePickups()
        updateParticles()
        updateShrines()
        updateCharmSites()
        updateBoss()
        updateAmbient()

        let b = world.biome(Tile(player.pos))
        if b != lastBiome, activeShrine == nil, activeSite == nil {
            lastBiome = b
            showBanner(b.name, "")
        }
        updateSongLand()
        if player.hp <= 0 && phase == .playing { die() }
    }

    func enter(_ p: Phase) {
        phase = p
        phaseTicks = 0
        // Nobody sees when the button is let go meanwhile.
        if p != .playing { player.charge = 0 }
    }
    func play(_ s: Sound) { if soundQueue.count < 32 { soundQueue.append(s) } }
    public func drainSounds() -> [Sound] { defer { soundQueue.removeAll() }; return soundQueue }
    func showBanner(_ t: String, _ sub: String) { banner = (t, sub, 0) }

    /// One more heart for good, and all of them full.
    func gainHeart() {
        player.vessel += 2
        player.hp = player.maxHP
        heartAge = 0
    }

    public var mood: Mood {
        switch phase {
        case .title, .kingFalls, .victory: return .title
        default: break
        }
        if bossActive { return .boss }
        if activeShrine != nil || activeSite != nil { return .battle }
        switch songLand {
        case .meadow: return isDay ? .villageDay : .village
        case .autumn: return isDay ? .autumnDay : .autumn
        case .fen: return isDay ? .fenDay : .fen
        case .snow: return isDay ? .snowDay : .snow
        }
    }

    /// Between the moments when the lamps along the paths go out and when they are lit.
    var isDay: Bool { (0.28..<0.72).contains(timeOfDay) }

    /// Without this, a walk along a border would start the songs over and over.
    private func updateSongLand() {
        songLandAge = lastBiome == songLand ? 0 : songLandAge + 1
        if songLandAge >= Self.songPatience { songLand = lastBiome }
    }

    /// Somewhere else all at once, so that the music follows at once.
    func arrive(in b: Biome) {
        lastBiome = b
        songLand = b
        songLandAge = 0
    }

    /// In a crowd, blows land in almost every step. Stopping for each would turn the fight into a slide show.
    func stopForHit(_ steps: Int) {
        guard hitStopRest == 0 else { return }
        hitStop = steps
        hitStopRest = 20
    }

    /// One heart is left, or only half of it.
    var onLastHeart: Bool {
        switch phase {
        case .playing, .dialogue, .map, .paused: player.hp > 0 && player.hp <= 2
        case .title, .dead, .kingFalls, .victory: false
        }
    }

    /// The last heart can be heard, and beats faster when only half of it is left. It waits while the game does.
    private func updatePeril() {
        let last = onLastHeart, gap = player.hp == 1 ? 48 : 64
        // The first beat comes when the blow has been heard.
        if last && peril == 0 { beatAge = gap - 24 }
        peril = clamp(peril + (last ? 1 : -1) / 40, 0, 1)
        guard !last || phase == .playing else { return }
        beatAge += 1
        if last && beatAge >= gap {
            beatAge = 0
            play(.heartbeat)
        }
    }

    // MARK: - Camera and light

    var cameraTarget: Vec2 {
        switch phase {
        case .title:
            let a = Float(tick) * 0.0025
            return world.village.center + Vec2(cos(a) * 46, sin(a) * 26 - 6)
        case .kingFalls: return sun.ground - Vec2(0, 20)
        case .victory: return lanternPos - Vec2(0, 20)
        default: return player.pos - Vec2(0, 8)
        }
    }

    /// A critically damped spring: it eases in and out, and never overshoots.
    /// Runs every step, even during hit-stop and dialogue, so it never jerks.
    private func updateCamera() {
        guard phase != .paused && phase != .map else { return }
        let stiffness: Float = phase == .victory || phase == .kingFalls ? 0.04 : 0.17
        let pull = (cameraTarget - camera) * (stiffness * stiffness)
        cameraVelocity = (cameraVelocity + pull) * (1 / (1 + 2 * stiffness + stiffness * stiffness))
        camera += cameraVelocity
    }

    func snapCamera() {
        camera = cameraTarget
        cameraVelocity = .zero
        previousCamera = camera
        previousPlayerPos = player.pos
    }

    func updateAmbient() {
        let keys: [(Float, RGB)] = [
            (0.00, RGB(0.24, 0.28, 0.52)), (0.18, RGB(0.26, 0.30, 0.54)), (0.25, RGB(0.66, 0.56, 0.72)),
            (0.30, RGB(1.00, 0.82, 0.70)), (0.37, RGB(1.00, 0.98, 0.93)), (0.62, RGB(1.00, 0.98, 0.93)),
            (0.71, RGB(1.02, 0.83, 0.60)), (0.77, RGB(0.90, 0.56, 0.50)), (0.84, RGB(0.40, 0.35, 0.60)),
            (1.00, RGB(0.24, 0.28, 0.52)),
        ]
        var target = keys[0].1
        for i in 1..<keys.count where timeOfDay >= keys[i - 1].0 && timeOfDay <= keys[i].0 {
            target = RGB.mix(keys[i - 1].1, keys[i].1, (timeOfDay - keys[i - 1].0) / (keys[i].0 - keys[i - 1].0))
        }
        // Shrines are gloomy until cleansed; the fen never fully brightens.
        let here = Tile(player.pos)
        var shut: Float = 0
        if world.shrines.contains(where: { !$0.cleared && $0.center.distance(to: here) < 8 }) {
            target = RGB.mix(target, RGB(0.30, 0.26, 0.48), 0.75)
            shut = 1
        } else if world.biome(here) == .fen {
            target = RGB.mix(target, RGB(0.45, 0.55, 0.50), 0.35)
            shut = 0.4
        }
        gloom = lerp(gloom, phase == .title ? 0 : shut, 0.03)
        if phase == .title { target = RGB(0.34, 0.33, 0.58) }
        ambient = RGB.mix(ambient, target, phase == .title ? 1 : 0.03)
    }

    // MARK: - Death

    private func die() {
        stats.deaths += 1
        play(.death)
        droppedCoins = player.coins
        if player.coins > 0 {
            // It lies there until someone comes back for it, however long that takes.
            pickups.append(Pickup(kind: .purse(player.coins), pos: player.pos, vel: .zero))
            player.coins = 0
        }
        burst(player.body, "WCcU", count: 30, speed: 2)
        enter(.dead)
    }

    private func respawn() {
        resume(at: villageRespawn)
        arrive(in: .meadow)
        showBanner("The lantern calls you back", droppedCoins > 0 ? "Your \(droppedCoins) glimmers lie where you fell" : "")
    }

    /// Calls off any fight and puts the player at `p`, in full health.
    func resume(at p: Vec2) {
        player.hp = player.maxHP
        player.pos = p
        player.knock = .zero
        player.swing = 0
        player.spinning = false
        player.charge = 0
        player.roll = 0
        player.drinking = 0
        player.invulnerable = 120
        dismissEnemies()
        projectiles.removeAll()
        hazards.removeAll()
        if let s = activeShrine { world.setGates(shrine: s, closed: false) }
        activeShrine = nil
        activeSite = nil
        if bossActive || bossNight { timeOfDay = 0.36 }
        bossActive = false
        bossIntro = 0
        bossNight = false
        enter(.playing)
        snapCamera()
    }
}
