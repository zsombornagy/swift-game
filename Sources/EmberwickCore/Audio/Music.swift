import Foundation

public enum Mood: Sendable { case title, village, wild, battle, boss }

/// A tiny tracker. Each song is a chord progression plus a hand-written lead;
/// bass, arpeggio and drums are derived from the chords.
struct Music {
    struct Song {
        let bpm: Float
        /// Root (MIDI) and quality for each bar.
        let chords: [(root: Int, minor: Bool)]
        /// Eight characters per bar, one per eighth note. Hex digits count up
        /// `scale` from `key`; '-' sustains and '.' rests.
        let lead: [String]
        let key: Int
        let scale: [Int]
        let drums: String
        let arp: Float
        let drive: Bool
    }

    private static let major = [0, 2, 4, 7, 9], minor = [0, 2, 3, 5, 7, 8, 10]

    static func song(_ m: Mood) -> Song {
        switch m {
        case .title:
            Song(bpm: 76, chords: [(50, false), (57, false), (59, true), (55, false)],
                 lead: ["5---7---", "6-5-4---", "3---5---", "4-------", "5---7---", "8-7-6---", "5-3-4---", "3-------"],
                 key: 62, scale: major, drums: "........", arp: 0.07, drive: false)
        case .village:
            Song(bpm: 96, chords: [(55, false), (52, true), (48, false), (50, false)],
                 lead: ["3-5-6-5-", "4---3-2-", "3-4-5---", "4-------", "3-5-6-8-", "7---6-5-", "4-5-3---", "2-------"],
                 key: 67, scale: major, drums: "k.h.s.h.", arp: 0.06, drive: false)
        case .wild:
            Song(bpm: 104, chords: [(45, true), (53, false), (48, false), (43, false)],
                 lead: ["4---6-7-", "8---7-4-", "6---4-2-", "3-------", "4---6-7-", "9---8-7-", "6-7-4---", "........"],
                 key: 57, scale: minor, drums: "k..hs..h", arp: 0.06, drive: false)
        case .battle:
            Song(bpm: 138, chords: [(40, true), (40, true), (48, false), (50, false)],
                 lead: ["7.7.9-7-", "6.6.7-4-", "5.5.7-9-", "8-7-6---", "7.7.9-B-", "A.9.7-4-", "5-6-7-9-", "8-------"],
                 key: 64, scale: minor, drums: "khshkksh", arp: 0.08, drive: true)
        case .boss:
            Song(bpm: 152, chords: [(38, true), (46, false), (43, true), (45, false)],
                 lead: ["7-6-7-9-", "A---9-7-", "6-7-9-7-", "8-------", "E-D-B-9-", "A---C---", "B-A-9-7-", "8---6---"],
                 key: 62, scale: minor, drums: "kkshkksh", arp: 0.09, drive: true)
        }
    }

    private var mood: Mood?
    private var wanted = Mood.title
    private var step = 0
    private var countdown = 0

    mutating func request(_ m: Mood) { wanted = m }

    private static func hz(_ midi: Int) -> Float { 440 * pow(2, Float(midi - 69) / 12) }

    /// Advances one sample; returns any notes that start on it.
    mutating func advance() -> [Synth.Voice] {
        if countdown > 0 { countdown -= 1; return [] }
        // Change songs on a beat, immediately for urgent ones.
        if mood != wanted && (step % 4 == 0 || mood == nil) { mood = wanted; step = 0 }
        let s = Self.song(mood ?? wanted)
        let sixteenth = Int(Float(Synth.sampleRate) * 60 / s.bpm / 4)
        countdown = sixteenth - 1
        defer { step += 1 }
        var out: [Synth.Voice] = []
        func note(_ w: Synth.Wave, _ midi: Int, _ steps: Float, _ vol: Float, attack: Int = 200) {
            let f = Self.hz(midi)
            out.append(Synth.Voice(wave: w, freq: f, freqEnd: f, duration: Int(Float(sixteenth) * steps), volume: vol, attack: attack))
        }
        let bar = step / 16, pos = step % 16
        let chord = s.chords[bar % s.chords.count]
        let tones = [0, chord.minor ? 3 : 4, 7, 12]

        // Bass
        if s.drive ? pos % 2 == 0 : pos == 0 || pos == 10 {
            note(.triangle, chord.root - (chord.root > 47 ? 12 : 0) + (s.drive && pos % 8 == 6 ? 12 : 0), s.drive ? 2 : 8, 0.30)
        }
        // Arpeggio
        if s.drive || pos % 2 == 0 {
            let pattern = [0, 1, 2, 3, 2, 1, 2, 1]
            note(.pulse(0.125), chord.root + 12 + tones[pattern[(s.drive ? pos : pos / 2) % 8]], 3, s.arp)
        }
        // Lead
        if pos % 2 == 0 {
            let line = Array(s.lead[bar % s.lead.count])
            if let degree = line[pos / 2].hexDigitValue {
                var held = 1
                while pos / 2 + held < 8 && line[pos / 2 + held] == "-" { held += 1 }
                let midi = s.key - 12 + degree / s.scale.count * 12 + s.scale[degree % s.scale.count]
                note(.pulse(0.25), midi, Float(held * 2) + 2, 0.12, attack: 500)
            }
            switch Array(s.drums)[pos / 2] {
            case "k": out.append(.init(wave: .triangle, freq: 150, freqEnd: 40, duration: 5200, volume: 0.45))
            case "s": out.append(.init(wave: .noise, freq: 7000, freqEnd: 3000, duration: 5000, volume: 0.13))
            case "h": out.append(.init(wave: .noise, freq: 16000, freqEnd: 14000, duration: 1500, volume: 0.05))
            default: break
            }
        }
        return out
    }
}
