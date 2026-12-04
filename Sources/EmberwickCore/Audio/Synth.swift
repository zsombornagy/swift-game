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
        /// Noise like wind rather than like static. It is loudest around `freq`.
        var air = false
        /// Dies away quickly at first and slowly at the end, like something that was struck.
        var struck = false
        var low: Float = 0, lower: Float = 0, soft: Float = 0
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
            case .noise where air:
                lfsr = (lfsr >> 1) ^ (lfsr & 1 == 1 ? 0xB400 : 0)
                let w = 2 * .pi * hz / Float(Synth.sampleRate), a = w / (1 + w)
                low += (Float(lfsr & 0xFFFF) / 32768 - 1 - low) * a
                lower += (low - lower) * a
                soft += (low - lower - soft) * a
                // What is left gets quieter the deeper it is.
                s = soft * min(8, 1.3 / a.squareRoot())
            case .noise:
                if wrapped || age == 1 {
                    lfsr = (lfsr >> 1) ^ (lfsr & 1 == 1 ? 0xB400 : 0)
                    held = Float(lfsr & 0xFFFF) / 32768 - 1
                }
                s = held * 0.7
            }
            var fade = (1 - t) * (1 - t * 0.4)
            if hold > 0 { fade += (min(1, (1 - t) * 8) - fade) * hold }
            if struck { fade *= fade }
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
    /// How loud songs and effects are, 0 to 1.
    var musicGain: Float = 1, soundGain: Float = 1
    /// The same on the way there, since a sudden change clicks.
    private var gains: (music: Float, sound: Float) = (1, 1)
    /// Samples so far.
    private var clock = 0
    var variety = Variety()

    public init() {}

    public mutating func setMood(_ m: Mood) { music.request(m) }

    public mutating func trigger(_ s: Sound) {
        guard voices.count < 48, let (pitch, wait) = variety.next(s, at: clock) else { return }
        for var v in s.voices {
            v.freq *= pitch
            v.freqEnd *= pitch
            v.delay += wait
            // Or the same noise would come out every time.
            v.lfsr = variety.seed()
            voices.append(v)
        }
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
            gains.music += (musicGain - gains.music) * 0.002
            gains.sound += (soundGain - gains.sound) * 0.002
            for k in voices.indices { dry += voices[k].next() * (voices[k].music ? gains.music : gains.sound) }
            if i & 63 == 0 { voices.removeAll { $0.finished } }
            let wet = echo[echoPos]
            echo[echoPos] = (dry + wet * 0.9) * 0.28
            echoPos = (echoPos + 1) % echo.count
            let x = (dry + wet) * 0.8
            // Soft clip: loud moments saturate instead of crackling.
            out[i] = muted ? 0 : x / (1 + abs(x))
        }
        clock += count
        return out
    }
}
