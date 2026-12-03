/// Danger that lies on the ground for a while, or runs along it.
struct Hazard: Sendable {
    enum Kind: Sendable { case frost, embers }
    let kind: Kind
    let pos: Vec2
    var age = 0
    /// The step at which it is gone. It fades before that, and is harmless while it does.
    var end: Int
    /// A ring only gets one try.
    var struck = false

    static let fade = 14
    /// How far it reaches. The ring of ice grows, and is only dangerous at its edge.
    var radius: Float {
        switch kind {
        case .frost: 10 + Float(age) * 1.7
        case .embers: 11
        }
    }
    /// How much of it is there, 0 to 1.
    var strength: Float { smoothstep(0, 10, Float(age)) * (1 - smoothstep(Float(end - Self.fade), Float(end), Float(age))) }
    var hurts: Bool { age >= warning && age < end - Self.fade }
    /// Embers only smoke at first, so that nobody is burned by what they could not see coming.
    private var warning: Int {
        switch kind {
        case .frost: 4
        case .embers: 24
        }
    }
    /// How hot it is, 0 to 1.
    var heat: Float { smoothstep(0, Float(warning), Float(age)) * strength }

    /// Whether it touches someone whose feet are at `p`.
    func reaches(_ p: Vec2) -> Bool {
        switch kind {
        case .frost: !struck && abs(p.distance(to: pos) - radius) < 6
        case .embers: p.distance(to: pos) < radius
        }
    }

    static func ring(_ p: Vec2) -> Hazard { Hazard(kind: .frost, pos: p, end: 58) }
    static func embers(_ p: Vec2) -> Hazard { Hazard(kind: .embers, pos: p, end: 190) }
}

extension Game {
    func updateHazards() {
        for i in hazards.indices {
            hazards[i].age += 1
            let h = hazards[i]
            guard h.hurts, h.reaches(player.pos) else { continue }
            // Who rolls when it comes is through, even if the roll carries them along with it.
            hazards[i].struck = true
            // It comes along the ground, so it pushes away from its middle.
            hurtPlayer(1, from: h.pos - Vec2(0, 8))
        }
        hazards.removeAll { $0.age >= $0.end }
    }

    /// A blade through embers scatters them.
    func quench(_ reached: (Vec2) -> Bool) {
        for i in hazards.indices where hazards[i].kind == .embers && hazards[i].age < hazards[i].end - Hazard.fade && reached(hazards[i].pos) {
            hazards[i].end = hazards[i].age + Hazard.fade
            burst(hazards[i].pos, "yOoS", count: 10, speed: 1.5)
            play(.quench)
        }
    }

    /// The fight is over.
    func calmHazards() {
        for i in hazards.indices { hazards[i].end = min(hazards[i].end, hazards[i].age + Hazard.fade) }
    }
}
