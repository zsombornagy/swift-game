public enum Mood: CaseIterable, Sendable {
    case title, village, autumn, fen, snow, battle, boss
    /// The lands around the village. A theme may have one song for all of them, called "wild".
    static let wilds: [Mood] = [.autumn, .fen, .snow]
    /// What themes call its song.
    var name: String {
        switch self {
        case .title: "title"
        case .village: "village"
        case .autumn: "autumn"
        case .fen: "fen"
        case .snow: "snow"
        case .battle: "battle"
        case .boss: "boss"
        }
    }
}

/// Plays the song that suits the mood.
struct Music {
    /// The game's own songs, in short: a sparse melody over long, open chords. A quiet echo of the melody is
    /// derived from it, and so is the pulse of the fights.
    private struct Sketch {
        let bpm: Int
        /// One line per bar, one character per eighth note. Hex digits count up `scale` from an octave below `key`; '-' sustains
        /// and '.' rests. The fights have bars of seven and ten.
        let melody: [String]
        let key: Int
        let scale: [Int]
        let voice: TrackerSong.Instrument
        /// How many rows later the echo comes.
        let echo: Int
        /// Bass and two voices above it (MIDI), from the bar they start in until the next ones do. A drone of 0 is none.
        let chords: [Int: (bass: Int, low: Int, high: Int)]
        /// Where the bass strikes in every bar. Without it, the bass is a drone.
        var pulse = ""
        /// One bar after the other, over and over.
        var drums: [String] = []
    }

    private static func sketch(_ m: Mood) -> Sketch {
        let bell = TrackerSong.Instrument(name: "Bell", wave: .triangle, volume: 17, attack: 4, ring: 10)
        let flute = TrackerSong.Instrument(name: "Flute", wave: .pulse(0.5), volume: 7, attack: 70, ring: 2, hold: 35, vibrato: 16)
        let reed = TrackerSong.Instrument(name: "Reed", wave: .pulse(0.25), volume: 10, attack: 25, ring: 2, hold: 30, vibrato: 12)
        switch m {
        case .title:
            // Five notes with two half steps among them, and a D that never quite settles.
            return Sketch(bpm: 60, melody: [
                "5---8---", "7-------", "........", "4---3---", "5---9-8-", "7-6-----", "3-------", "........",
                "8---A---", "9---7---", "6-------", "........"],
                key: 74, scale: [0, 2, 3, 7, 8], voice: bell, echo: 3,
                chords: [0: (38, 57, 64), 4: (46, 57, 65), 6: (43, 58, 62), 8: (38, 57, 65), 10: (45, 52, 64)])
        case .village:
            // The raised fourth keeps home a little strange.
            return Sketch(bpm: 72, melody: [
                "4---8---", "6-5-4---", "3-------", "........", "4---7---", "9---8-6-", "5-------", "........",
                "2---4-3-", "1-------", "6---4---", "........", "5-4-2---", "3-------", "4-------", "........"],
                key: 79, scale: [0, 2, 4, 6, 7, 9, 11], voice: bell, echo: 3,
                chords: [0: (43, 62, 66), 2: (43, 61, 64), 4: (40, 59, 66), 6: (45, 61, 64), 8: (43, 59, 66), 10: (47, 62, 66), 12: (40, 59, 64),
                         14: (38, 57, 62)])
        case .autumn:
            // Warm, with a reed as low as a voice and a drum like embers settling.
            return Sketch(bpm: 66, melody: [
                "7-----8-", "7-------", "4-------", "........", "7---9---", "8-7-----", "5-------", "........",
                "4---5-7-", "B-------", "A-9-8---", "7-------", "........", "3---4---", "1-------", "0-------"],
                key: 62, scale: [0, 2, 3, 5, 7, 9, 10], voice: reed, echo: 6,
                chords: [0: (38, 57, 65), 4: (43, 59, 62), 6: (40, 55, 59), 8: (41, 57, 60), 10: (36, 55, 64), 12: (43, 55, 62), 14: (45, 57, 64),
                         15: (38, 57, 65)],
                drums: ["k.......", "........", "k.....k.", "........"])
        case .fen:
            // Half steps everywhere. The two voices of the choir creep past each other, and now and then something drips.
            let hollow = TrackerSong.Instrument(name: "Hollow", wave: .pulse(0.5), volume: 7, attack: 170, ring: 3, hold: 25, vibrato: 24)
            return Sketch(bpm: 54, melody: [
                "5-----4-", "3-------", "........", "........", "8---7---", "5-------", "........", "1-0-----",
                "........", "4---5---", "9-----8-", "........", "........", "3---2---", "1-------", "........"],
                key: 76, scale: [0, 1, 3, 4, 6, 7, 9, 10], voice: hollow, echo: 7,
                chords: [0: (40, 52, 58), 2: (40, 53, 58), 4: (40, 52, 59), 6: (41, 53, 59), 8: (41, 52, 60), 10: (40, 53, 59), 12: (39, 52, 58),
                         14: (40, 52, 59)],
                drums: ["......d.", "........", "..d.....", "........", "........"])
        case .snow:
            // Bare fifths and glass, with hardly any ground below.
            let glass = TrackerSong.Instrument(name: "Glass", wave: .triangle, volume: 13, attack: 2, ring: 16)
            return Sketch(bpm: 56, melody: [
                "3-------", "5-------", "........", "........", "8-------", "7---4---", "........", "........",
                "3---1---", "........", "6-------", "5-------", "........", "........", "4---3---", "........"],
                key: 86, scale: [0, 2, 6, 7, 11], voice: glass, echo: 5,
                chords: [0: (50, 62, 69), 4: (0, 64, 71), 6: (0, 61, 68), 8: (45, 57, 64), 10: (0, 64, 71), 12: (0, 62, 69), 14: (0, 61, 68)])
        case .battle:
            return Sketch(bpm: 112, melody: [
                "7--8--7", "-------", "5--4---", ".......", "7--8-A-", "9------", "8--7--5", "4------"],
                key: 64, scale: [0, 1, 4, 5, 7, 8, 10], voice: reed, echo: 2,
                chords: [0: (40, 52, 59), 2: (41, 53, 60), 3: (40, 52, 59), 6: (38, 53, 57), 7: (40, 52, 59)],
                pulse: "x..x.x.", drums: ["k..h.s.", "k....s."])
        case .boss:
            return Sketch(bpm: 126, melody: [
                "7---8-7---", "B-----A-9-", "8---------", "..........", "7---8-9---", "B---C-----", "B-A-9-8---", "7---------"],
                key: 62, scale: [0, 1, 4, 5, 7, 8, 11], voice: reed, echo: 3,
                chords: [0: (38, 50, 57), 2: (39, 51, 58), 3: (38, 50, 57), 5: (43, 50, 58), 6: (39, 51, 55), 7: (38, 50, 57)],
                pulse: "x..x..x.x.", drums: ["k..h..k.s.", "k.....k.s."])
        }
    }

    /// Writes a sketch out as patterns, one for each bar.
    static func original(_ m: Mood) -> TrackerSong {
        let s = sketch(m), driven = !s.pulse.isEmpty
        typealias Cell = TrackerSong.Cell
        let rows = s.melody[0].count * 2, total = rows * s.melody.count
        var song = TrackerSong(bpm: s.bpm, rows: rows, order: Array(s.melody.indices))
        song.instruments = [
            s.voice,
            .init(name: "Choir", wave: .triangle, volume: driven ? 6 : 8, attack: driven ? 250 : 1100, ring: 6, hold: 60, vibrato: 7),
            driven ? .init(name: "Bass", wave: .triangle, volume: 30, attack: 5) : .init(name: "Drone", wave: .triangle, volume: 14, attack: 600, ring: 6, hold: 70),
            .init(name: "Drum", wave: .triangle, volume: driven ? 42 : 26, attack: 2, drum: (driven ? 140 : 95, 38, driven ? 130 : 420)),
            .init(name: "Snare", wave: .noise, volume: 9, attack: 1, drum: (5000, 2200, 110)),
            .init(name: "Hat", wave: .noise, volume: 4, attack: 1, drum: (15000, 12000, 34)),
        ]
        if s.drums.contains(where: { $0.contains("d") }) {
            song.instruments.append(.init(name: "Drip", wave: .triangle, volume: 5, attack: 1, drum: (700, 1500, 70)))
        }
        // All bars in a row, because an echo may reach into the next one.
        var cells = [Cell](repeating: Cell(), count: total * TrackerSong.channels)
        func put(_ row: Int, _ channel: Int, _ c: Cell) { cells[row % total * TrackerSong.channels + channel] = c }
        for (bar, text) in s.melody.enumerated() {
            let start = bar * rows, strikes = Array(s.pulse)
            let drums = s.drums.isEmpty ? [] : Array(s.drums[bar % s.drums.count])
            let chord = s.chords[bar]
            if let c = chord {
                put(start, 4, Cell(note: c.low, instrument: 1))
                put(start, 5, Cell(note: c.high, instrument: 1))
                if !driven { put(start, 2, Cell(note: c.bass > 0 ? c.bass : Cell.off, instrument: 2)) }
            }
            for (k, mark) in text.enumerated() {
                let row = start + k * 2
                if let degree = mark.hexDigitValue {
                    let note = s.key - 12 + degree / s.scale.count * 12 + s.scale[degree % s.scale.count]
                    put(row, 0, Cell(note: note, instrument: 0))
                    put(row + s.echo, 1, Cell(note: note, instrument: 0, volume: 5))
                } else if mark == "." && k == 0 {
                    put(row, 0, Cell(note: Cell.off))
                }
                if driven && strikes[k] == "x" {
                    // The chord that still sounds.
                    let now = (0...bar).reversed().lazy.compactMap { s.chords[$0] }.first!
                    put(row, 2, Cell(note: now.bass, instrument: 2, volume: k == 0 ? 15 : 11))
                }
                guard k < drums.count else { continue }
                switch drums[k] {
                case "k": put(row, 3, Cell(note: 60, instrument: 3))
                case "s": put(row, 3, Cell(note: 60, instrument: 4))
                case "h": put(row, 3, Cell(note: 60, instrument: 5))
                case "d": put(row, 3, Cell(note: 60, instrument: 6))
                default: break
                }
            }
        }
        let size = rows * TrackerSong.channels
        song.patterns = s.melody.indices.map { Array(cells[($0 * size)..<(($0 + 1) * size)]) }
        return song
    }

    private static let songs: [Mood: TrackerSong] = {
        var out: [Mood: TrackerSong] = [:]
        for m in Mood.allCases { out[m] = Theme.current.song(m) ?? original(m) }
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
    var stopped = false { didSet { if stopped { cut = true } } }
    /// Set when the notes that still sound belong to a song that is over.
    var cut = false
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
        if mood != wanted && (row % 4 == 0 || mood == nil) && fixed == nil {
            (mood, position, row) = (wanted, 0, 0)
            cut = true
        }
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
