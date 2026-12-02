public enum Mood: CaseIterable, Sendable {
    case title, village, wild, battle, boss
    /// What themes call its song.
    var name: String {
        switch self {
        case .title: "title"
        case .village: "village"
        case .wild: "wild"
        case .battle: "battle"
        case .boss: "boss"
        }
    }
}

/// Plays the song that suits the mood.
struct Music {
    /// The game's own songs, in short: a chord progression plus a hand-written lead.
    /// Bass, arpeggio and drums are derived from the chords.
    private struct Sketch {
        let bpm: Int
        /// Root (MIDI) and quality for each bar.
        let chords: [(root: Int, minor: Bool)]
        /// Eight characters per bar, one per eighth note. Hex digits count up
        /// `scale` from `key`; '-' sustains and '.' rests.
        let lead: [String]
        let key: Int
        let scale: [Int]
        let drums: String
        /// Volume of the arpeggio in percent.
        let arp: Int
        let drive: Bool
    }

    private static let major = [0, 2, 4, 7, 9], minor = [0, 2, 3, 5, 7, 8, 10]

    private static func sketch(_ m: Mood) -> Sketch {
        switch m {
        case .title:
            Sketch(bpm: 76, chords: [(50, false), (57, false), (59, true), (55, false)],
                 lead: ["5---7---", "6-5-4---", "3---5---", "4-------", "5---7---", "8-7-6---", "5-3-4---", "3-------"],
                 key: 62, scale: major, drums: "........", arp: 7, drive: false)
        case .village:
            Sketch(bpm: 96, chords: [(55, false), (52, true), (48, false), (50, false)],
                 lead: ["3-5-6-5-", "4---3-2-", "3-4-5---", "4-------", "3-5-6-8-", "7---6-5-", "4-5-3---", "2-------"],
                 key: 67, scale: major, drums: "k.h.s.h.", arp: 6, drive: false)
        case .wild:
            Sketch(bpm: 104, chords: [(45, true), (53, false), (48, false), (43, false)],
                 lead: ["4---6-7-", "8---7-4-", "6---4-2-", "3-------", "4---6-7-", "9---8-7-", "6-7-4---", "........"],
                 key: 57, scale: minor, drums: "k..hs..h", arp: 6, drive: false)
        case .battle:
            Sketch(bpm: 138, chords: [(40, true), (40, true), (48, false), (50, false)],
                 lead: ["7.7.9-7-", "6.6.7-4-", "5.5.7-9-", "8-7-6---", "7.7.9-B-", "A.9.7-4-", "5-6-7-9-", "8-------"],
                 key: 64, scale: minor, drums: "khshkksh", arp: 8, drive: true)
        case .boss:
            Sketch(bpm: 152, chords: [(38, true), (46, false), (43, true), (45, false)],
                 lead: ["7-6-7-9-", "A---9-7-", "6-7-9-7-", "8-------", "E-D-B-9-", "A---C---", "B-A-9-7-", "8---6---"],
                 key: 62, scale: minor, drums: "kkshkksh", arp: 9, drive: true)
        }
    }

    /// Writes a sketch out as patterns, one for each bar.
    static func original(_ m: Mood) -> TrackerSong {
        let s = sketch(m)
        typealias Cell = TrackerSong.Cell
        var song = TrackerSong(bpm: s.bpm, rows: 16, order: Array(s.lead.indices))
        song.instruments = [
            .init(name: "Lead", wave: .pulse(0.25), volume: 12, attack: 11, ring: 2),
            .init(name: "Arpeggio", wave: .pulse(0.125), volume: s.arp, attack: 5, ring: s.drive ? 2 : 1),
            .init(name: "Bass", wave: .triangle, volume: 30, attack: 5, ring: s.drive ? 0 : 2),
            .init(name: "Kick", wave: .triangle, volume: 45, attack: 1, drum: (150, 40, 118)),
            .init(name: "Snare", wave: .noise, volume: 13, attack: 1, drum: (7000, 3000, 113)),
            .init(name: "Hat", wave: .noise, volume: 5, attack: 1, drum: (16000, 14000, 34)),
        ]
        let drums = Array(s.drums)
        for bar in s.lead.indices {
            var cells = [Cell](repeating: Cell(), count: 16 * TrackerSong.channels)
            let chord = s.chords[bar % s.chords.count], line = Array(s.lead[bar])
            let tones = [0, chord.minor ? 3 : 4, 7, 12], pattern = [0, 1, 2, 3, 2, 1, 2, 1]
            for row in 0..<16 {
                let at = row * TrackerSong.channels
                if row % 2 == 0 {
                    if let degree = line[row / 2].hexDigitValue {
                        cells[at] = Cell(note: s.key - 12 + degree / s.scale.count * 12 + s.scale[degree % s.scale.count], instrument: 0)
                    } else if line[row / 2] == "." { cells[at] = Cell(note: Cell.off) }
                    switch drums[row / 2] {
                    case "k": cells[at + 3] = Cell(note: 60, instrument: 3)
                    case "s": cells[at + 3] = Cell(note: 60, instrument: 4)
                    case "h": cells[at + 3] = Cell(note: 60, instrument: 5)
                    default: break
                    }
                }
                if s.drive || row % 2 == 0 {
                    cells[at + 1] = Cell(note: chord.root + 12 + tones[pattern[(s.drive ? row : row / 2) % 8]], instrument: 1)
                }
                if s.drive ? row % 2 == 0 : row == 0 || row == 10 {
                    cells[at + 2] = Cell(note: chord.root - (chord.root > 47 ? 12 : 0) + (s.drive && row % 8 == 6 ? 12 : 0), instrument: 2)
                } else if !s.drive && row == 6 { cells[at + 2] = Cell(note: Cell.off) }
            }
            song.patterns.append(cells)
        }
        return song
    }

    private static let songs: [Mood: TrackerSong] = {
        var out: [Mood: TrackerSong] = [:]
        for m in Mood.allCases { out[m] = Theme.current.songs[m] ?? original(m) }
        return out
    }()

    /// Plays instead of the songs for the moods. Only the music page sets it.
    var fixed: TrackerSong? {
        didSet {
            // It may have become shorter while it plays.
            guard let s = fixed else { return }
            if position >= s.order.count { position = 0 }
            if row >= s.rows { row = 0 }
        }
    }
    var stopped = false
    /// The row that started last, counted from the start of the song.
    private(set) var sounding = 0

    private var mood: Mood?
    private var wanted = Mood.title
    private var position = 0, row = 0
    /// Stays on one pattern.
    private var looping = false
    private var countdown = 0

    mutating func request(_ m: Mood) { wanted = m }

    mutating func start(position p: Int, row r: Int, looping: Bool) {
        guard let s = fixed else { return }
        (position, row, countdown) = (clamp(p, 0, s.order.count - 1), clamp(r, 0, s.rows - 1), 0)
        self.looping = looping
        stopped = false
    }

    static func rowSamples(_ s: TrackerSong) -> Int { Int(Float(Synth.sampleRate) * 60 / Float(s.bpm) / 4) }

    /// Advances one sample; returns any notes that start on it.
    mutating func advance() -> [Synth.Voice] {
        if stopped { return [] }
        if countdown > 0 { countdown -= 1; return [] }
        // Change songs on a beat, immediately for urgent ones.
        if mood != wanted && (row % 4 == 0 || mood == nil) && fixed == nil { (mood, position, row) = (wanted, 0, 0) }
        guard let s = fixed ?? Self.songs[mood ?? wanted] else { return [] }
        let samples = Self.rowSamples(s)
        countdown = samples - 1
        sounding = position * s.rows + row
        var out: [Synth.Voice] = []
        for c in 0..<TrackerSong.channels {
            let cell = s.cell(position, row, c)
            guard cell.note >= 0 else { continue }
            let rows = s.length(position, row, c, looping: looping)
            out.append(TrackerSong.voice(s.instruments[cell.instrument], note: cell.note, rows: rows, rowSamples: samples, volume: cell.volume))
        }
        row += 1
        if row == s.rows {
            row = 0
            if !looping { position = (position + 1) % s.order.count }
        }
        return out
    }
}
