public enum Sound: CaseIterable, Sendable {
    case swing, hit, kill, hurt, roll, step, cut, coin, heal, chest, talk, blip, confirm
    case shoot, clink, squeak, charge, thud, gate, summon, fanfare, roar, death, unravel, sunburst, victory
}

/// Software synthesizer for effects and music. Pull-based and single-threaded:
/// the platform layer asks for samples whenever its queue runs low.
public struct Synth {
    public static let sampleRate = 44_100

    enum Wave { case pulse(Float), triangle, saw, noise }

    struct Voice {
        var wave: Wave
        var freq: Float
        var freqEnd: Float
        var duration: Int
        var volume: Float
        var attack: Int = 60
        var delay: Int = 0
        /// From 0, fading all the way, to 1, steady until shortly before the end.
        var hold: Float = 0
        /// In semitones.
        var vibrato: Float = 0
        /// Whether it belongs to a song, and how many samples are left once that song is over.
        var music = false
        var fading: Int?
        var age = 0
        var phase: Float = 0
        var lfsr: UInt32 = 0xACE1
        var held: Float = 0

        mutating func next() -> Float {
            if delay > 0 { delay -= 1; return 0 }
            let t = Float(age) / Float(duration)
            age += 1
            var hz = freq + (freqEnd - freq) * t
            if vibrato > 0 { hz *= 1 + vibrato * 0.0595 * sin(Float(age) * 2 * .pi * 5.5 / Float(Synth.sampleRate)) }
            phase += hz / Float(Synth.sampleRate)
            let wrapped = phase >= 1
            if wrapped { phase -= phase.rounded(.down) }
            let s: Float
            switch wave {
            case .pulse(let duty): s = phase < duty ? 1 - duty : -duty
            case .triangle: s = (phase < 0.5 ? phase * 4 - 1 : 3 - phase * 4) * 0.9
            case .saw: s = (phase * 2 - 1) * 0.6
            case .noise:
                if wrapped || age == 1 {
                    lfsr = (lfsr >> 1) ^ (lfsr & 1 == 1 ? 0xB400 : 0)
                    held = Float(lfsr & 0xFFFF) / 32768 - 1
                }
                s = held * 0.7
            }
            var fade = (1 - t) * (1 - t * 0.4)
            if hold > 0 { fade += (min(1, (1 - t) * 8) - fade) * hold }
            if let left = fading {
                fade *= Float(left) / Float(Self.farewell)
                fading = max(0, left - 1)
            }
            return s * min(1, Float(age) / Float(attack)) * fade * volume
        }
        var finished: Bool { age >= duration || fading == 0 }
        /// Long notes of the last song die away under the next.
        static let farewell = Synth.sampleRate * 9 / 10
    }

    private var voices: [Voice] = []
    var music = Music()
    private var echo = [Float](repeating: 0, count: Synth.sampleRate * 3 / 10)
    private var echoPos = 0
    public var muted = false

    public init() {}

    public mutating func setMood(_ m: Mood) { music.request(m) }

    public mutating func trigger(_ s: Sound) {
        guard voices.count < 48 else { return }
        for v in Self.patch(s) { voices.append(v) }
    }

    mutating func play(_ v: Voice) { if voices.count < 48 { voices.append(v) } }

    public mutating func render(_ count: Int) -> [Float] {
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let notes = music.advance()
            if music.cut {
                music.cut = false
                for k in voices.indices where voices[k].music && voices[k].fading == nil { voices[k].fading = Voice.farewell }
            }
            voices.append(contentsOf: notes)
            var dry: Float = 0
            for k in voices.indices { dry += voices[k].next() }
            if i & 63 == 0 { voices.removeAll { $0.finished } }
            let wet = echo[echoPos]
            echo[echoPos] = (dry + wet * 0.9) * 0.28
            echoPos = (echoPos + 1) % echo.count
            let x = (dry + wet) * 0.8
            // Soft clip: loud moments saturate instead of crackling.
            out[i] = muted ? 0 : x / (1 + abs(x))
        }
        return out
    }

    private static func patch(_ s: Sound) -> [Voice] {
        func v(_ w: Wave, _ a: Float, _ b: Float, _ ms: Int, _ vol: Float, at: Int = 0) -> Voice {
            Voice(wave: w, freq: a, freqEnd: b, duration: ms * sampleRate / 1000, volume: vol, delay: at * sampleRate / 1000)
        }
        func arpeggio(_ notes: [Float], _ step: Int, _ ms: Int, _ vol: Float) -> [Voice] {
            notes.enumerated().map { v(.pulse(0.25), $1, $1, ms, vol, at: $0 * step) }
        }
        switch s {
        case .swing: return [v(.noise, 9000, 2500, 110, 0.22)]
        case .hit: return [v(.noise, 5000, 900, 90, 0.4), v(.pulse(0.5), 320, 90, 90, 0.35)]
        case .kill: return [v(.noise, 6000, 400, 260, 0.35), v(.pulse(0.25), 520, 60, 240, 0.3)]
        case .hurt: return [v(.pulse(0.5), 240, 70, 260, 0.5), v(.noise, 3000, 500, 160, 0.3)]
        case .roll: return [v(.noise, 1500, 4500, 170, 0.18)]
        case .step: return [v(.noise, 1400, 700, 28, 0.06)]
        case .cut: return [v(.noise, 12000, 6000, 80, 0.2)]
        case .coin: return [v(.pulse(0.25), 988, 988, 60, 0.18), v(.pulse(0.25), 1319, 1319, 220, 0.18, at: 60)]
        case .heal: return arpeggio([523, 659, 784], 60, 200, 0.2)
        case .chest: return arpeggio([392, 494, 587, 784, 988], 70, 260, 0.22)
        case .talk: return [v(.pulse(0.5), 420, 380, 26, 0.07)]
        case .blip: return [v(.pulse(0.25), 660, 880, 60, 0.16)]
        case .confirm: return arpeggio([523, 784, 1047], 70, 260, 0.22)
        case .shoot: return [v(.pulse(0.125), 760, 220, 160, 0.2), v(.noise, 4000, 1500, 90, 0.12)]
        case .clink: return [v(.pulse(0.125), 1760, 1700, 120, 0.24), v(.triangle, 2640, 2600, 160, 0.2)]
        case .squeak: return [v(.pulse(0.125), 1500, 2300, 90, 0.1)]
        case .charge: return [v(.noise, 500, 1800, 420, 0.35), v(.triangle, 70, 130, 420, 0.45)]
        case .thud: return [v(.triangle, 130, 35, 280, 0.8), v(.noise, 1200, 200, 220, 0.4)]
        case .gate: return [v(.noise, 700, 250, 520, 0.4), v(.triangle, 90, 50, 520, 0.5)]
        case .summon: return [v(.pulse(0.25), 110, 440, 420, 0.22), v(.pulse(0.25), 116, 466, 420, 0.18)]
        case .fanfare: return arpeggio([392, 523, 659, 784, 1047, 1319], 95, 520, 0.24)
        case .roar: return [v(.noise, 900, 150, 1100, 0.5), v(.pulse(0.5), 95, 38, 1100, 0.45), v(.pulse(0.25), 101, 41, 1100, 0.3)]
        case .death: return [v(.pulse(0.25), 440, 415, 220, 0.3), v(.pulse(0.25), 349, 330, 220, 0.3, at: 200),
                             v(.pulse(0.25), 262, 98, 900, 0.3, at: 400)]
        case .unravel:
            // Climbs faster and louder until the burst.
            return (0..<20).map { k in
                let t = Float(k) / 20, f: Float = 131 * pow(2, Float([0, 4, 7, 12][k % 4] + k / 4 * 5) / 12)
                return v(.triangle, f, f * 1.02, 420, 0.08 + 0.22 * t, at: 300 + Int(2150 * (1 - (1 - t) * (1 - t))))
            }
        case .sunburst:
            return [v(.noise, 7000, 120, 1900, 0.5), v(.triangle, 110, 28, 1700, 0.9)]
                + [262, 392, 523, 659, 1047].map { v(.pulse(0.25), $0, $0, 2200, 0.1) }
        case .victory: return arpeggio([262, 330, 392, 523, 659, 784, 1047, 1319, 1568], 120, 900, 0.24)
        }
    }
}
