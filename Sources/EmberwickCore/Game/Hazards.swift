/// Danger that lies on the ground for a while, or runs along it.
struct Hazard: Sendable {
    enum Kind: Sendable { case frost }
    let kind: Kind
    let pos: Vec2
    var age = 0
    /// The step at which it is gone. It fades before that, and is harmless while it does.
    var end: Int
    /// A ring only gets one try.
    var struck = false

    static let fade = 14
    /// A ring of ice, from the middle to its edge.
    var radius: Float { 10 + Float(age) * 1.7 }
    /// How much of it is there, 0 to 1.
    var strength: Float { smoothstep(0, 10, Float(age)) * (1 - smoothstep(Float(end - Self.fade), Float(end), Float(age))) }
    var hurts: Bool { age >= 4 && age < end - Self.fade }

    /// Whether it touches someone whose feet are at `p`.
    func reaches(_ p: Vec2) -> Bool {
        switch kind {
        case .frost: !struck && abs(p.distance(to: pos) - radius) < 6
        }
    }

    static func ring(_ p: Vec2) -> Hazard { Hazard(kind: .frost, pos: p, end: 58) }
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

    /// The fight is over.
    func calmHazards() {
        for i in hazards.indices { hazards[i].end = min(hazards[i].end, hazards[i].age + Hazard.fade) }
    }
}
