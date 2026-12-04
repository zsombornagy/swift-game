enum EnemyKind: Int, Sendable, CaseIterable {
    case slime, bat, husk, golem, king

    var maxHP: Int { [3, 3, 5, 10, 220][rawValue] }
    /// Damage in half hearts.
    var contactDamage: Int { [1, 1, 1, 2, 2][rawValue] }
    /// Feet box used against terrain.
    var half: Vec2 { [Vec2(5, 3), Vec2(4, 3), Vec2(4, 3), Vec2(7, 4), Vec2(10, 5)][rawValue] }
    /// Body circle used against swords and the player.
    var radius: Float { [7, 6, 7, 10, 14][rawValue] }
    /// How far above the feet the body circle sits.
    var bodyHeight: Float { [5, 10, 8, 9, 18][rawValue] }
    var flies: Bool { self == .bat || self == .king }
    /// Knockback multiplier.
    var lightness: Float { [1, 1.2, 0.9, 0.25, 0][rawValue] }
    var coins: ClosedRange<Int> { [1...2, 1...2, 2...3, 3...5, 0...0][rawValue] }
}

enum EnemyState: Sendable {
    case spawning, idle, windup, acting, recovering
}

struct Enemy: Sendable {
    let id: Int
    let kind: EnemyKind
    let biome: Biome
    var pos: Vec2
    var home: Vec2
    var vel = Vec2.zero
    var knock = Vec2.zero
    var hp: Int
    /// What it began with.
    private(set) var fullHP: Int
    var state = EnemyState.idle
    var timer = 0
    var cooldown = 60
    var age = 0
    var flash = 0
    var frozen = 0
    var z: Float = 0
    var faceLeft = false
    /// Index into `World.spawns`, or the shrine being fought over.
    var spawn: Int?
    var shrine: Int?
    /// Index into `World.charms`, for those who guard one.
    var site: Int?
    /// Called up for a fight. They see further, and nobody but the fight sends them away.
    var summoned: Bool { shrine != nil || site != nil }
    var lastSwing = -1
    /// Which attack is running, for the king and for golems: 0 is a charge and 1 a slam.
    var move = 0
    /// The land whose power the king uses now, the one before it, and for how many steps.
    var power: Biome?
    var powerBefore: Biome?
    var powerAge = 0
    /// Two slimes in one, as they grow in Mirefen.
    private(set) var big = false

    init(id: Int, kind: EnemyKind, biome: Biome, pos: Vec2, hp: Int? = nil) {
        self.id = id
        self.kind = kind
        self.biome = biome
        self.pos = pos
        home = pos
        fullHP = hp ?? kind.maxHP
        self.hp = fullHP
    }
    var radius: Float { big ? 10.5 : kind.radius }
    var body: Vec2 { Vec2(pos.x, pos.y - (big ? 7.5 : kind.bodyHeight) - z) }

    mutating func grow() {
        big = true
        hp = 6
    }
}

struct Projectile: Sendable {
    /// A returned bolt was knocked back by the sword.
    enum Kind: Sendable { case ember, dark, flameWave, returned }
    var kind: Kind
    var pos: Vec2
    var vel: Vec2
    var life: Int
    var friendly: Bool { kind == .flameWave || kind == .returned }
    var damage = 1
    var radius: Float { kind == .flameWave ? 9 : 4 }
    var swing = -1
    /// Who threw it.
    var from: Int?
}

struct Pickup: Sendable {
    enum Kind: Sendable, Equatable { case heart, coin, ember(Biome), purse(Int) }
    var kind: Kind
    var pos: Vec2
    var vel: Vec2
    var z: Float = 4
    var vz: Float = 1.6
    var age = 0
    /// Steps before it can be picked up, so that it is seen first.
    var wait = 25
    var isEmber: Bool { if case .ember = kind { true } else { false } }
    /// Hearts and coins sink into the ground in the end. Embers never do, nor does the money of the fallen.
    var lasts: Bool { if case .purse = kind { true } else { isEmber } }
    static let lifetime = 60 * 25
    var rise: Float { lasts ? 1 : clamp(Float(Pickup.lifetime - age) / 90, 0, 1) }
}

struct Particle: Sendable {
    var pos: Vec2
    var vel: Vec2
    var z: Float = 0
    var vz: Float = 0
    var life: Int
    var maxLife: Int
    var ramp: [UInt8]
    var size: Int = 1
}

struct Player: Sendable {
    static let half = Vec2(4, 3)
    static let swingFrames = 17
    static let spinFrames = 26
    /// How long the sword has to be held back, after the swing that comes first.
    static let chargeFrames = 28
    static let rollFrames = 20
    static let drinkFrames = 40
    static let potionLimit = 5

    var pos: Vec2
    var facing = Facing.down
    var aim = Vec2(0, 1)
    var knock = Vec2.zero
    var hp = 8
    /// Half hearts that were won for good. A charm may hold some of them back.
    var vessel = 8
    var maxHP: Int {
        switch charm {
        case .feather: max(2, vessel - 2)
        // Half of them, and never half a heart.
        case .glassHeart: (vessel / 2 + 1) / 2 * 2
        case .whirlwind, nil: vessel
        }
    }
    /// The charms that were found, and the one that is worn.
    var charms: Set<Charm> = []
    var charm: Charm?
    var coins = 0
    var damage = 1
    var cakes = 0
    var potions = 0
    /// Counts down while a potion is being drunk. A hit puts an end to it.
    var drinking = 0
    var embers: Set<Biome> = []
    var walk: Float = 0
    var moving = false

    /// Counts down while a swing is out. `swingID` makes each swing hit once.
    var swing = 0
    var swingID = 0
    var swingSide: Float = 1
    var attackBuffer = 0
    /// The swing that is out goes all the way round.
    var spinning = false
    /// Counts up while the sword is held back, and stays at `chargeTime` until it is let go.
    var charge = 0
    var charged: Bool { charge >= chargeTime }
    var chargeTime: Int { charm == .whirlwind ? Self.chargeFrames / 2 : Self.chargeFrames }
    var swingLength: Int { spinning ? Self.spinFrames : Self.swingFrames }
    /// How far the blade gets, from the middle of the body.
    var reach: Float { spinning ? Game.swordReach + 8 : swingReach }
    var swingReach: Float { charm == .whirlwind ? Game.swordReach - 6 : Game.swordReach }
    /// What it does to whoever it hits. In the time that a spin takes, there could be five swings.
    var blow: Int { spinning ? damage * 3 : damage }

    var roll = 0
    var rollCooldown = 0
    var rollDir = Vec2.zero
    /// For how many steps they have leaned against a stone.
    var pushing = 0
    var invulnerable = 0
    var hurtFlash = 0
    /// The ember being held aloft while its description is read.
    var holding: Biome?

    /// Where the blade is at `t`, 0 to 1. A spin ends where a swing would, one time round later.
    func swingAngle(at t: Float) -> Float {
        let eased = smoothstep(0, spinning ? 0.8 : 0.65, t)
        return aim.angle + swingSide * (eased * (spinning ? 2.5 + 2 * .pi : 2.5) - 1.25)
    }

    var body: Vec2 { Vec2(pos.x, pos.y - 8) }
    var lightRadius: Float { 62 + Float(embers.count) * 12 }
}

struct NPC: Sendable {
    enum Role: Int, Sendable { case elder, smith, baker, child, trader }
    let role: Role
    let pos: Vec2
    /// Only matters for traders, who each belong to a land.
    var land = Biome.meadow
    var talks = 0
    var name: String {
        role == .trader ? ["Clover", "Sorrel", "Nettle", "Juniper"][land.rawValue] : ["Elder Maren", "Toll the Smith", "Bryn", "Pip"][role.rawValue]
    }
}

struct Dialogue: Sendable {
    enum Offer: Sendable { case whetstone, heartCake, potion, lightLantern, wear(Charm), charms, sendHome(Int) }
    var speaker: String
    var pages: [String]
    var page = 0
    var shown = 0
    /// If set, the last page asks a yes/no question.
    var offer: Offer?
    /// Potions that change hands when the last page opens.
    var gift = 0
    /// A banner to show once the box is closed, when there is room for it.
    var news: (text: String, sub: String)?
}
