import Foundation

public enum Phase: Sendable { case title, playing, dialogue, map, paused, dead, victory }

public struct Stats: Sendable {
    public var ticks = 0
    public var kills = 0
    public var deaths = 0
    public var damageTaken = 0
    public var grassCut = 0
    public var chests = 0
}

/// The whole simulation. Advances in fixed 1/60 s steps and is deterministic:
/// the same seed and inputs always produce the same game.
public final class Game {
    public static let width = 384
    public static let height = 216

    public internal(set) var phase = Phase.title
    public internal(set) var stats = Stats()
    public internal(set) var tick = 0
    /// Sounds requested since the platform layer last asked.
    public internal(set) var soundQueue: [Sound] = []
    public let seed: UInt64

    var world: World
    var rng: RNG
    var player: Player
    var enemies: [Enemy] = []
    var projectiles: [Projectile] = []
    var pickups: [Pickup] = []
    var particles: [Particle] = []
    var npcs: [NPC] = []
    var dialogue: Dialogue?
    var nextEnemyID = 1

    var previousHeld: Buttons = []
    var pressed: Buttons = []

    var camera: Vec2
    var shake: Float = 0
    var hitStop = 0
    var phaseTicks = 0

    /// 0..<1; 0.5 is noon, 0 is midnight.
    var timeOfDay: Float = 0.36
    var ambient = RGB(1, 1, 1)
    var lastBiome = Biome.meadow
    var banner = (text: "", sub: "", age: 10_000)

    /// Shrine fight in progress.
    var activeShrine: Int?
    var wave = 0
    var waveDelay = 0

    var bossActive = false
    var bossIntro = 0
    var lanternLit = false
    var victoryDelay = 0

    // Rendering state; never read by the simulation.
    var canvas = Canvas(width: Game.width, height: Game.height)
    var ui = Canvas(width: Game.width, height: Game.height)
    var lighting = Lighting(width: Game.width, height: Game.height)
    var painter: GroundPainter
    var mapImage: Sprite?
    var worldDim: Float = 0
    public internal(set) var frame = [UInt32](repeating: 0xFF00_0000, count: Game.width * Game.height)

    public init(seed: UInt64) {
        self.seed = seed
        world = World(seed: seed)
        painter = GroundPainter(seed: seed)
        rng = RNG(seed: seed ^ 0x5EED)
        player = Player(pos: .zero)
        camera = .zero
        player.pos = villageRespawn
        camera = player.pos
        npcs = world.npcTiles.enumerated().map { NPC(role: NPC.Role(rawValue: $0.offset)!, pos: $0.element.center + Vec2(0, 5)) }
    }

    var villageRespawn: Vec2 { world.village.center + Vec2(0, 30) }
    var lanternPos: Vec2 { world.village.center + Vec2(0, 6) }

    // MARK: - Frame

    public func update(_ input: Input) {
        tick += 1
        phaseTicks += 1
        pressed = input.held.subtracting(previousHeld)
        previousHeld = input.held
        banner.age += 1

        switch phase {
        case .title:
            updateAmbient()
            if phaseTicks > 20, !pressed.isDisjoint(with: [.attack, .confirm, .interact]) {
                play(.confirm)
                enter(.playing)
                showBanner(Biome.meadow.name, "Find the elder by the Great Lantern")
            }
        case .playing:
            if pressed.contains(.pause) { enter(.paused); play(.blip); return }
            if pressed.contains(.map) { enter(.map); play(.blip); return }
            stats.ticks += 1
            if hitStop > 0 { hitStop -= 1; return }
            step(input)
        case .dialogue:
            updateDialogue()
        case .map:
            if !pressed.isDisjoint(with: [.map, .pause, .roll, .confirm]) { enter(.playing); play(.blip) }
        case .paused:
            if !pressed.isDisjoint(with: [.pause, .confirm]) { enter(.playing); play(.blip) }
        case .dead:
            updateParticles()
            if phaseTicks > 70, !pressed.isDisjoint(with: [.attack, .confirm, .interact]) { respawn() }
        case .victory:
            updateParticles()
            celebrate()
            if phaseTicks > 260, !pressed.isDisjoint(with: [.confirm, .interact]) { enter(.playing); play(.confirm) }
        }
    }

    private func step(_ input: Input) {
        timeOfDay += 1 / (60 * 300)
        if timeOfDay >= 1 { timeOfDay -= 1 }
        if bossActive { timeOfDay = 0 }

        updatePlayer(input)
        updateSpawns()
        updateEnemies()
        updateProjectiles()
        updatePickups()
        updateParticles()
        updateShrines()
        updateBoss()
        updateCamera()
        updateAmbient()

        let b = world.biome(Tile(player.pos))
        if b != lastBiome, activeShrine == nil {
            lastBiome = b
            showBanner(b.name, "")
        }
        if player.hp <= 0 && phase == .playing { die() }
    }

    func enter(_ p: Phase) { phase = p; phaseTicks = 0 }
    func play(_ s: Sound) { if soundQueue.count < 32 { soundQueue.append(s) } }
    public func drainSounds() -> [Sound] { defer { soundQueue.removeAll() }; return soundQueue }
    func showBanner(_ t: String, _ sub: String) { banner = (t, sub, 0) }

    public var mood: Mood {
        switch phase {
        case .title, .victory: return .title
        default: break
        }
        if bossActive { return .boss }
        if activeShrine != nil { return .battle }
        return lastBiome == .meadow ? .village : .wild
    }

    // MARK: - Camera and light

    private func updateCamera() {
        let target = player.pos + player.aim * 12 - Vec2(0, 8)
        camera += (target - camera) * 0.09
        shake *= 0.86
    }

    private func updateAmbient() {
        let keys: [(Float, RGB)] = [
            (0.00, RGB(0.24, 0.27, 0.50)), (0.18, RGB(0.26, 0.29, 0.52)), (0.26, RGB(0.86, 0.68, 0.74)),
            (0.34, RGB(1.00, 0.98, 0.93)), (0.66, RGB(1.00, 0.98, 0.93)), (0.75, RGB(0.98, 0.70, 0.52)),
            (0.84, RGB(0.38, 0.35, 0.58)), (1.00, RGB(0.24, 0.27, 0.50)),
        ]
        var target = keys[0].1
        for i in 1..<keys.count where timeOfDay >= keys[i - 1].0 && timeOfDay <= keys[i].0 {
            target = RGB.mix(keys[i - 1].1, keys[i].1, (timeOfDay - keys[i - 1].0) / (keys[i].0 - keys[i - 1].0))
        }
        // Shrines are gloomy until cleansed; the fen never fully brightens.
        let here = Tile(player.pos)
        if world.shrines.contains(where: { !$0.cleared && $0.center.distance(to: here) < 8 }) {
            target = RGB.mix(target, RGB(0.30, 0.26, 0.48), 0.75)
        } else if world.biome(here) == .fen {
            target = RGB.mix(target, RGB(0.45, 0.55, 0.50), 0.35)
        }
        if phase == .title { target = RGB(0.34, 0.33, 0.58) }
        ambient = RGB.mix(ambient, target, phase == .title ? 1 : 0.03)
    }

    // MARK: - Death and victory

    private func die() {
        stats.deaths += 1
        play(.death)
        burst(player.body, "WCcU", count: 30, speed: 2)
        enter(.dead)
    }

    private func respawn() {
        player.hp = player.maxHP
        player.pos = villageRespawn
        player.knock = .zero
        player.swing = 0
        player.roll = 0
        player.invulnerable = 120
        enemies.removeAll()
        projectiles.removeAll()
        for i in world.spawns.indices { world.spawns[i].alive = false }
        if let s = activeShrine { world.setGates(shrine: s, closed: false) }
        activeShrine = nil
        if bossActive { timeOfDay = 0.36 }
        bossActive = false
        bossIntro = 0
        camera = player.pos
        lastBiome = .meadow
        enter(.playing)
        showBanner("The lantern calls you back", "")
    }

    func win() {
        lanternLit = true
        bossActive = false
        timeOfDay = 0.30
        projectiles.removeAll()
        for e in enemies { burst(e.body, "Yyoo", count: 12, speed: 1.5) }
        enemies.removeAll()
        camera = lanternPos - Vec2(0, 20)
        play(.victory)
        enter(.victory)
    }

    private func celebrate() {
        ambient = RGB.mix(ambient, RGB(1, 0.97, 0.9), 0.02)
        if tick % 5 == 0 {
            let p = lanternPos + Vec2(rng.range(-8, 8), -48)
            particles.append(Particle(pos: p, vel: Vec2(rng.range(-0.8, 0.8), rng.range(-1.2, -0.3)), life: 90, maxLife: 90,
                                      ramp: Pal.ramp("WYyOo"), size: 2))
        }
    }
}
