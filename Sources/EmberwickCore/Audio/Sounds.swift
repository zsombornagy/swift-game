public enum Sound: CaseIterable, Sendable {
    // The player. Steps depend on the ground.
    case swing, charged, spin, hurt, roll, stepSoft, stepWet, stepSnow, stepWood, stepStone, cut, drink, heal, heartbeat, death
    // Monsters, which fall apart in different ways.
    case hit, splat, flutter, rattle, crumble, squeak, shoot, dark, charge, thud, clink, crack, returned, slam, quench
    // Stones in a ruin.
    case grind, settle
    // Finds and talk.
    case coin, chest, flask, talk, blip, confirm
    // Shrines and the king.
    case gate, summon, cleansed, fanfare, roar, unravel, sunburst, victory
}

/// No two steps or blows sound quite the same. This is not the game's own chance, which sounds must not touch.
struct Variety {
    private var rng = RNG(seed: 11)
    private var last: [Sound: Int] = [:]
    /// How many glimmers came one after the other.
    private var streak = 0
    /// Glimmers climb these, in semitones, and start over.
    private static let ladder = [0, 2, 5, 7, 9, 12]

    mutating func seed() -> UInt32 { UInt32(rng.int(1..<0xFFFF)) }

    /// The pitch to play it at and how many samples to wait. Nil if it would only make the same sound louder.
    mutating func next(_ s: Sound, at now: Int) -> (pitch: Float, wait: Int)? {
        let rate = Synth.sampleRate, before = last[s]
        if s == .coin {
            // A heap of them trickles instead of landing all at once.
            let at = max(now, (before ?? -rate) + rate * 55 / 1000)
            guard at - now < rate / 2 else { return nil }
            streak = at - (before ?? -rate) < rate * 6 / 10 ? streak + 1 : 0
            last[s] = at
            return (pow(2, Float(Self.ladder[streak % Self.ladder.count]) / 12), at - now)
        }
        if let before, now - before < rate * 35 / 1000 { return nil }
        last[s] = now
        let spread = s.spread
        return (spread > 0 ? 1 + rng.range(-spread, spread) : 1, 0)
    }
}

extension Sound {
    /// How far the pitch strays. Whatever has a melody stays in tune.
    fileprivate var spread: Float {
        switch self {
        case .talk: 0.14
        case .stepSoft, .stepWet, .stepSnow, .stepWood, .stepStone, .cut: 0.12
        case .swing, .spin, .hurt, .roll, .hit, .splat, .flutter, .rattle, .crumble, .squeak, .shoot, .dark, .charge, .thud, .crack, .grind: 0.07
        case .clink, .returned: 0.03
        default: 0
        }
    }

    /// Milliseconds from the first half of a heartbeat to the second.
    static let secondBeat = 230

    /// Soft and low, made of wind, wood, stone and bells. The bells ring D, E, A and B, which suit nearly all the songs.
    var voices: [Synth.Voice] {
        typealias Voice = Synth.Voice
        func v(_ w: Synth.Wave, _ a: Float, _ b: Float, _ ms: Int, _ vol: Float, at: Int = 0, attack: Int = 1) -> Voice {
            Voice(wave: w, freq: a, freqEnd: b, duration: ms * Synth.sampleRate / 1000, volume: vol,
                  attack: attack * Synth.sampleRate / 1000, delay: at * Synth.sampleRate / 1000)
        }
        func wind(_ a: Float, _ b: Float, _ ms: Int, _ vol: Float, at: Int = 0, attack: Int = 1) -> Voice {
            var out = v(.noise, a, b, ms, vol, at: at, attack: attack)
            out.air = true
            return out
        }
        // The overtones of a bell are out of tune and die first.
        func bell(_ f: Float, _ ms: Int, _ vol: Float, at: Int = 0) -> [Voice] {
            var out = [v(.triangle, f, f, ms, vol, at: at), v(.triangle, f * 2.01, f * 2.01, ms / 2, vol * 0.3, at: at),
                       v(.triangle, f * 5.4, f * 5.4, ms / 7, vol * 0.1, at: at)]
            for k in out.indices { out[k].struck = true }
            return out
        }
        func bells(_ notes: [Float], _ step: Int, _ ms: Int, _ vol: Float) -> [Voice] {
            var out: [Voice] = []
            for (k, f) in notes.enumerated() { out += bell(f, ms, vol, at: k * step) }
            return out
        }
        let d4: Float = 293.7, a4: Float = 440, d5: Float = 587.3, e5: Float = 659.3, a5: Float = 880, b5: Float = 987.8
        let d6: Float = 1174.7
        switch self {
        case .swing: return [wind(700, 3000, 150, 0.4, attack: 30)]
        case .charged: return bell(a5, 420, 0.16) + bell(e5 * 2, 520, 0.13, at: 50)
        case .spin: return [wind(500, 2600, 330, 0.5, attack: 60), wind(900, 3400, 260, 0.35, at: 130, attack: 60), v(.triangle, 150, 330, 260, 0.2, attack: 50)]
        case .hurt: return [v(.triangle, 190, 60, 280, 0.7), wind(1200, 300, 200, 0.5), v(.pulse(0.5), 220, 85, 200, 0.14)]
        case .roll: return [wind(500, 1500, 230, 0.3, attack: 50)]
        case .stepSoft: return [wind(520, 300, 50, 0.09, attack: 4)]
        case .stepWet: return [wind(700, 350, 85, 0.09, attack: 8), v(.triangle, 240, 480, 45, 0.02, at: 25)]
        case .stepSnow: return [wind(2400, 1200, 75, 0.06, attack: 10), wind(3000, 2100, 40, 0.035, at: 45)]
        case .stepWood: return [v(.triangle, 185, 125, 60, 0.09), wind(900, 500, 40, 0.05)]
        case .stepStone: return [wind(1500, 900, 36, 0.07), v(.triangle, 420, 360, 22, 0.03)]
        case .cut: return [wind(4200, 2400, 100, 0.26, attack: 6)]
        case .drink: return (0..<3).map { v(.triangle, 210 + Float($0) * 30, 430 + Float($0) * 40, 80, 0.26, at: $0 * 180, attack: 12) }
        case .heal: return bells([d5, a5, d6], 90, 700, 0.22)
        case .heartbeat:
            // The wind is for small speakers, which leave out the rest.
            return [(0, Float(1)), (Self.secondBeat, 0.7)].flatMap { at, vol in
                [v(.triangle, 98, 46, 170, 0.62 * vol, at: at, attack: 8), wind(330, 150, 110, 0.4 * vol, at: at, attack: 8)]
            }
        case .death:
            // The light goes out.
            return bells([d5, a4, d4], 300, 1200, 0.3) + [wind(1300, 120, 1700, 0.5, at: 200, attack: 300), v(.triangle, 147, 49, 1300, 0.35, at: 600, attack: 80)]
        case .hit: return [v(.triangle, 230, 70, 100, 0.48), wind(2600, 700, 80, 0.5)]
        case .splat: return [wind(800, 220, 220, 0.5), v(.triangle, 300, 80, 150, 0.35), v(.triangle, 130, 430, 90, 0.2, at: 60, attack: 10)]
        case .flutter: return [v(.triangle, 1300, 350, 200, 0.2)] + (0..<4).map { wind(2200 - Float($0) * 400, 700, 70, 0.4, at: $0 * 60, attack: 12) }
        case .rattle: return [v(.triangle, 200, 60, 180, 0.4)] + (0..<6).map { wind(2600 - Float($0) * 280, 1200, 45, 0.5 - Float($0) * 0.05, at: $0 * 38) }
        case .crumble:
            return [v(.triangle, 115, 34, 380, 0.7), wind(500, 140, 560, 0.7)] + (0..<5).map { wind(1100 - Float($0) * 120, 400, 80, 0.45, at: 70 + $0 * $0 * 22) }
        case .squeak: return [v(.triangle, 1900, 2700, 80, 0.09, attack: 8), wind(1500, 800, 70, 0.25, attack: 15), wind(1400, 700, 70, 0.2, at: 85, attack: 15)]
        case .shoot: return [wind(1600, 500, 230, 0.4, attack: 12), v(.triangle, 480, 170, 160, 0.16)]
        case .dark: return [wind(300, 900, 240, 0.35, attack: 60), v(.triangle, 150, 70, 260, 0.35), v(.triangle, 158, 74, 260, 0.25)]
        case .charge: return [wind(200, 900, 430, 0.5, attack: 140), v(.triangle, 62, 120, 430, 0.5, attack: 60)]
        case .thud: return [v(.triangle, 125, 32, 320, 0.8), wind(700, 140, 280, 0.6)]
        case .clink: return bell(a5 * 2, 280, 0.24) + bell(1245 * 2, 200, 0.12)
        case .crack: return [v(.triangle, 330, 60, 150, 0.4), wind(2200, 500, 90, 0.5), wind(1300, 350, 160, 0.45, at: 55)]
        case .grind: return [wind(420, 260, 260, 0.4, attack: 40), v(.triangle, 70, 58, 250, 0.3, attack: 30)]
        case .settle: return [v(.triangle, 130, 60, 200, 0.5), wind(700, 200, 130, 0.4)] + bell(a5, 600, 0.12, at: 60)
        case .quench: return [wind(5200, 1400, 260, 0.35), v(.triangle, 260, 90, 90, 0.2)]
        case .slam: return [v(.triangle, 120, 30, 360, 0.75), wind(600, 130, 300, 0.5)] + bell(e5 * 2, 500, 0.08, at: 40) + [wind(3200, 1500, 620, 0.3, at: 40, attack: 60)]
        case .returned: return [wind(900, 3200, 170, 0.35, attack: 20)] + bell(b5, 420, 0.2) + bell(e5 * 2, 520, 0.2, at: 45)
        case .coin: return bell(a5, 320, 0.17)
        case .chest:
            // The lid creaks first.
            return [v(.pulse(0.125), 70, 125, 190, 0.07, attack: 40), wind(600, 900, 190, 0.2, attack: 60)]
                + [d5, a5, b5, d6].enumerated().flatMap { bell($1, 800, 0.2, at: 160 + $0 * 95) }
        case .flask: return bell(b5 * 2, 260, 0.14) + bell(e5 * 2, 420, 0.2, at: 80) + [v(.triangle, 300, 520, 90, 0.1, at: 170, attack: 15)]
        case .talk: return [v(.triangle, 330, 290, 34, 0.1, attack: 5)]
        case .blip: return bell(e5, 110, 0.2)
        case .confirm: return bells([a4, d5, a5], 90, 800, 0.22)
        case .gate:
            return [wind(260, 170, 620, 0.9, attack: 60), v(.triangle, 72, 46, 620, 0.4, attack: 40), v(.triangle, 110, 34, 300, 0.6, at: 520), wind(600, 150, 220, 0.4, at: 520)]
        case .summon: return [v(.triangle, 110, 330, 560, 0.22, attack: 260), v(.triangle, 117, 349, 560, 0.2, attack: 260), wind(300, 2000, 560, 0.35, attack: 320)]
        case .cleansed: return bell(d4, 3000, 0.4) + bell(a4, 2600, 0.2, at: 60) + bell(d5, 2400, 0.16, at: 420)
        case .fanfare: return bells([d4, a4, d5, e5, a5, d6], 130, 1500, 0.24)
        case .roar:
            return [wind(480, 110, 1250, 0.8, attack: 90), v(.saw, 84, 36, 1200, 0.35, attack: 70), v(.saw, 89, 38, 1200, 0.3, attack: 70), v(.triangle, 58, 30, 1250, 0.5, attack: 40)]
        case .unravel:
            // Climbs faster and louder until the burst.
            return (0..<20).map { k in
                let t = Float(k) / 20, f: Float = 146.8 * pow(2, Float([0, 5, 7, 12][k % 4] + k / 4 * 5) / 12)
                return v(.triangle, f, f * 1.02, 420, 0.08 + 0.22 * t, at: 300 + Int(2150 * (1 - (1 - t) * (1 - t))), attack: 10)
            }
        case .sunburst:
            return [wind(5000, 120, 2100, 0.9), v(.triangle, 110, 28, 1700, 0.9)] + [d4, a4, d5, e5, a5].flatMap { bell($0, 3200, 0.14) }
        case .victory: return bells([d4, a4, d5, e5, a5, b5, d6, e5 * 2, a5 * 2], 170, 1900, 0.22)
        }
    }
}
