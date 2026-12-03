public enum Mood: CaseIterable, Sendable {
    case title, village, villageDay, autumn, autumnDay, fen, fenDay, snow, snowDay, battle, boss
    /// The lands around the village. A theme may have one song for all of them, called "wild".
    static let wilds: [Mood] = [.autumn, .fen, .snow]
    /// What plays in the same land after dark, for the songs of the day.
    var night: Mood? {
        switch self {
        case .villageDay: .village
        case .autumnDay: .autumn
        case .fenDay: .fen
        case .snowDay: .snow
        case .title, .village, .autumn, .fen, .snow, .battle, .boss: nil
        }
    }
    /// What themes call its song.
    var name: String {
        switch self {
        case .title: "title"
        case .village: "village"
        case .villageDay: "village-day"
        case .autumn: "autumn"
        case .autumnDay: "autumn-day"
        case .fen: "fen"
        case .fenDay: "fen-day"
        case .snow: "snow"
        case .snowDay: "snow-day"
        case .battle: "battle"
        case .boss: "boss"
        }
    }
}

/// Plays the song that suits the mood.
struct Music {
    /// The game's own songs, in short: a sparse melody over long, open chords, with a quiet echo. The fights and the
    /// songs of the day have a `Groove` instead of the echo and most of the chords.
    private struct Sketch {
        let bpm: Int
        /// One line per bar, one character per eighth note. Hex digits count up `scale` from an octave below `key`; '-' sustains
        /// and '.' rests. The boss has bars of ten.
        let melody: [String]
        let key: Int
        let scale: [Int]
        let voice: TrackerSong.Instrument
        /// How many rows later the echo comes.
        let echo: Int
        /// Bass and two voices above it (MIDI), from the bar they start in until the next ones do. A drone of 0 is none.
        let chords: [Int: (bass: Int, low: Int, high: Int)]
        /// One bar after the other, over and over.
        var drums: [String] = []
        var groove: Groove?

        func note(_ mark: Character) -> Int? {
            mark.hexDigitValue.map { key - 12 + $0 / scale.count * 12 + scale[$0 % scale.count] }
        }
    }

    /// What drives a fight, or ambles along by day. Every line is a bar with one character per sixteenth note, and the lines go round.
    private struct Groove {
        /// '0' is the root of the chord, '5' its fifth and '8' the root an octave above.
        let bass: [String]
        /// The notes of the chord, broken up: 0 and 1 are its two upper voices, 2 and 3 the same an octave higher, and 4 the root two
        /// octaves above the bass.
        let riff: [String]
        /// Which notes of the riff stand out.
        let accents: String
        /// Kick, snare, and a high and a low tom.
        let drums: [String]
        /// Closed and open hat.
        let hats: String
        var band = Groove.fight

        /// What plays it, in this order: riff, bass, choir, kick, snare, high and low tom, closed and open hat, and maybe a crash.
        static let fight: [TrackerSong.Instrument] = [
            .init(name: "Riff", wave: .pulse(0.125), volume: 11, attack: 2),
            // With overtones, or small speakers would leave it out.
            .init(name: "Bass", wave: .pulse(0.25), volume: 17, attack: 3, hold: 20),
            .init(name: "Choir", wave: .triangle, volume: 6, attack: 200, ring: 4, hold: 60, vibrato: 7),
            .init(name: "Kick", wave: .triangle, volume: 50, attack: 1, drum: (210, 40, 130)),
            .init(name: "Snare", wave: .noise, volume: 20, attack: 1, drum: (7000, 2400, 140)),
            .init(name: "Tom", wave: .triangle, volume: 36, attack: 1, drum: (260, 120, 150)),
            .init(name: "Floor", wave: .triangle, volume: 42, attack: 1, drum: (180, 75, 190)),
            .init(name: "Hat", wave: .noise, volume: 5, attack: 1, drum: (15000, 12000, 30)),
            .init(name: "Open", wave: .noise, volume: 8, attack: 1, drum: (14000, 10000, 85)),
            .init(name: "Crash", wave: .noise, volume: 13, attack: 1, drum: (12000, 5000, 900)),
        ]
        /// Strings, brushes and blocks of wood.
        static let stroll: [TrackerSong.Instrument] = [
            .init(name: "Pluck", wave: .pulse(0.25), volume: 6, attack: 3, ring: 2),
            .init(name: "Bass", wave: .triangle, volume: 20, attack: 6, ring: 1, hold: 10),
            .init(name: "Choir", wave: .triangle, volume: 4, attack: 300, ring: 4, hold: 60, vibrato: 7),
            .init(name: "Kick", wave: .triangle, volume: 22, attack: 2, drum: (130, 48, 120)),
            .init(name: "Brush", wave: .noise, volume: 4, attack: 4, drum: (6000, 3000, 90)),
            .init(name: "Block", wave: .triangle, volume: 9, attack: 1, drum: (840, 720, 45)),
            .init(name: "Log", wave: .triangle, volume: 12, attack: 1, drum: (520, 430, 60)),
            .init(name: "Shaker", wave: .noise, volume: 2, attack: 6, drum: (13000, 11000, 35)),
            .init(name: "Jingle", wave: .noise, volume: 3, attack: 3, drum: (15000, 13000, 80)),
        ]
    }

    private static func sketch(_ m: Mood) -> Sketch {
        let bell = TrackerSong.Instrument(name: "Bell", wave: .triangle, volume: 17, attack: 4, ring: 10)
        let reed = TrackerSong.Instrument(name: "Reed", wave: .pulse(0.25), volume: 10, attack: 25, ring: 2, hold: 30, vibrato: 12)
        let lead = TrackerSong.Instrument(name: "Lead", wave: .pulse(0.25), volume: 13, attack: 8, ring: 1, hold: 45, vibrato: 10)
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
        case .villageDay:
            // The tune of the night, awake: the fourth is an ordinary one, and somebody whistles.
            return Sketch(bpm: 100, melody: [
                "4---7-8-", "9---8-7-", "5-7-5---", "4-----..", "4---7-8-", "9---B-9-", "8-7-5-7-", "8-----..",
                "9-9-8-7-", "5---7---", "9-9-8-7-", "8---6---", "7-5-7-9-", "B---9---", "A-9-8-6-", "7-----..",
                "5-----7-", "4-----..", "8-----7-", "6-----..", "........", "........", "3-5-8-7-", "6---8---"],
                key: 79, scale: [0, 2, 4, 5, 7, 9, 11],
                voice: .init(name: "Whistle", wave: .triangle, volume: 15, attack: 18, ring: 1, hold: 40, vibrato: 8), echo: 0,
                chords: [0: (43, 59, 62), 1: (40, 55, 59), 2: (48, 55, 64), 3: (50, 57, 66), 4: (43, 59, 62), 5: (40, 55, 59), 6: (45, 60, 64),
                         7: (50, 57, 66), 8: (40, 55, 59), 9: (48, 55, 64), 10: (43, 59, 62), 11: (50, 57, 66), 12: (48, 55, 64), 13: (43, 59, 62),
                         14: (50, 60, 66), 15: (43, 59, 62), 16: (48, 55, 64), 17: (43, 59, 62), 18: (45, 60, 64), 19: (50, 57, 66), 20: (40, 55, 59),
                         21: (48, 55, 64), 22: (45, 60, 64), 23: (50, 57, 66)],
                groove: Groove(bass: ["0.....0.5.......", "0.....0.5...8..."], riff: ["0.1.4.1.2.1.4.1.", "4.1.0.1.2.1.4.1."], accents: "x.......x.......",
                               drums: ["k...s...k.k.s...", "k...s...k...s.t."], hats: "h.h.h.H.h.h.h.H.", band: Groove.stroll))
        case .autumn:
            // Warm, with a reed as low as a voice and a drum like embers settling.
            return Sketch(bpm: 66, melody: [
                "7-----8-", "7-------", "4-------", "........", "7---9---", "8-7-----", "5-------", "........",
                "4---5-7-", "B-------", "A-9-8---", "7-------", "........", "3---4---", "1-------", "0-------"],
                key: 62, scale: [0, 2, 3, 5, 7, 9, 10], voice: reed, echo: 6,
                chords: [0: (38, 57, 65), 4: (43, 59, 62), 6: (40, 55, 59), 8: (41, 57, 60), 10: (36, 55, 64), 12: (43, 55, 62), 14: (45, 57, 64),
                         15: (38, 57, 65)],
                drums: ["k.......", "........", "k.....k.", "........"])
        case .autumnDay:
            // A country dance in three, for a reed.
            return Sketch(bpm: 112, melody: [
                "4-7-8-", "9---8-", "8-6-8-", "5-----", "4-7-8-", "9---B-", "A-8-6-", "7---..",
                "B---9-", "A-8---", "5-7-A-", "9---8-", "9-8-9-", "8-6-4-", "4-6-8-", "7---..",
                "9-----", "B-----", "8-----", "A---8-", "7-----", "......", "6-4-6-", "8-----",
                "......", "......", "4-7-9-", "B-9-8-", "A---8-", "5-7-A-", "8-6-4-", "7---.."],
                key: 74, scale: [0, 2, 3, 5, 7, 9, 10],
                voice: .init(name: "Reed", wave: .pulse(0.25), volume: 9, attack: 20, ring: 1, hold: 40, vibrato: 12), echo: 0,
                chords: [0: (50, 57, 65), 2: (48, 55, 64), 3: (43, 59, 62), 4: (50, 57, 65), 5: (41, 57, 60), 6: (48, 55, 64), 7: (50, 57, 65),
                         8: (41, 57, 60), 9: (48, 55, 64), 10: (43, 59, 62), 11: (50, 57, 65), 12: (41, 57, 60), 13: (45, 60, 64), 15: (50, 57, 65),
                         16: (41, 57, 60), 18: (48, 55, 64), 20: (50, 57, 65), 22: (45, 60, 64), 24: (50, 57, 65), 26: (41, 57, 60), 28: (48, 55, 64),
                         29: (43, 59, 62), 30: (45, 60, 64), 31: (50, 57, 65)],
                groove: Groove(bass: ["0...........", "5.......0..."], riff: ["4...0.1.0.1.", "4.0.1.2.1.0."], accents: "x...........",
                               drums: ["k...s...s...", "k...s...s.t."], hats: "h...h.h.h.h.", band: Groove.stroll))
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
        case .fenDay:
            // Something small tiptoes from stone to stone.
            return Sketch(bpm: 92, melody: [
                "4.4.6-4-", "2---0-..", "5.5.7-5-", "4-----..", "4.4.6-4-", "7---5-3-", "2-3-4-5-", "6---4-..",
                "3-5-7---", "9---7-4-", "5-7-5-3-", "4-----..", "5-4-2---", "6-3-1---", "4-3-1-4-", "0-----..",
                "3-----5-", "4-----..", "5-----7-", "6-----..", "........", "........", "7-5-3---", "4---6---"],
                key: 76, scale: [0, 2, 3, 5, 7, 8, 10],
                voice: .init(name: "Pipe", wave: .pulse(0.5), volume: 8, attack: 12, hold: 35, vibrato: 6), echo: 0,
                chords: [0: (40, 55, 59), 2: (48, 55, 64), 3: (47, 62, 66), 4: (40, 55, 59), 5: (45, 60, 64), 6: (48, 55, 64), 7: (47, 62, 66),
                         8: (45, 60, 64), 9: (40, 55, 59), 10: (45, 60, 64), 11: (40, 55, 59), 12: (48, 55, 64), 13: (50, 57, 66), 14: (47, 62, 66),
                         15: (40, 55, 59), 16: (45, 60, 64), 17: (40, 55, 59), 18: (48, 55, 64), 19: (47, 62, 66), 20: (40, 55, 59), 21: (48, 55, 64),
                         22: (45, 60, 64), 23: (47, 62, 66)],
                groove: Groove(bass: ["0...5...0..5....", "0...5...0....8.."], riff: ["..0...1...0...1.", "..0...1...2...1."], accents: "..........x.....",
                               drums: ["k..t..T.k...t...", "k..t..T...t.T..."], hats: "....h.......h...", band: Groove.stroll))
        case .snow:
            // Bare fifths and glass, with hardly any ground below.
            let glass = TrackerSong.Instrument(name: "Glass", wave: .triangle, volume: 13, attack: 2, ring: 16)
            return Sketch(bpm: 56, melody: [
                "3-------", "5-------", "........", "........", "8-------", "7---4---", "........", "........",
                "3---1---", "........", "6-------", "5-------", "........", "........", "4---3---", "........"],
                key: 86, scale: [0, 2, 6, 7, 11], voice: glass, echo: 5,
                chords: [0: (50, 62, 69), 4: (0, 64, 71), 6: (0, 61, 68), 8: (45, 57, 64), 10: (0, 64, 71), 12: (0, 62, 69), 14: (0, 61, 68)])
        case .snowDay:
            // Sun on the snow, and a sleigh somewhere.
            return Sketch(bpm: 108, melody: [
                "2---4---", "1-2-1---", "0---2---", "3-2-0---", "2---4---", "6---4---", "5-4-3-5-", "4-----..",
                "5---7---", "6---4---", "5-5-4-3-", "4---2---", "3-4-5-7-", "4---2-0-", "1-2-1-..", "0-----..",
                "5-------", "4-----..", "3-----5-", "6-----..", "........", "........", "4-2-4-7-", "6---4---"],
                key: 86, scale: [0, 2, 4, 5, 7, 9, 11],
                voice: .init(name: "Chime", wave: .triangle, volume: 14, attack: 2, ring: 6), echo: 0,
                chords: [0: (50, 57, 66), 1: (45, 61, 64), 2: (47, 62, 66), 3: (43, 59, 62), 4: (50, 57, 66), 5: (45, 61, 64), 6: (43, 59, 62),
                         7: (45, 61, 64), 8: (47, 62, 66), 9: (42, 57, 61), 10: (43, 59, 62), 11: (50, 57, 66), 12: (43, 59, 62), 13: (50, 57, 66),
                         14: (45, 61, 64), 15: (50, 57, 66), 16: (43, 59, 62), 17: (50, 57, 66), 18: (43, 59, 62), 19: (45, 61, 64), 20: (47, 62, 66),
                         21: (43, 59, 62), 22: (50, 57, 66), 23: (45, 61, 64)],
                groove: Groove(bass: ["0.......5.......", "0.......5...8..."], riff: ["4.0.1.0.4.0.1.0.", "4.0.1.0.2.0.1.0."], accents: "x.......x.......",
                               drums: ["k.......k.......", "k.......k...s..."], hats: "H.h.H.h.H.h.H.h.", band: Groove.stroll))
        case .battle:
            // Four beats, with accents in groups of three that pull against them.
            return Sketch(bpm: 140, melody: [
                "7-78--9-", "8-7-----", "C--B--A-", "9--8--7-", "7-78--9-", "B-A-9---", "A--8--A-", "C--A--8-",
                "E--D--C-", "B-C-A---", "B--A--9-", "8-9-7---", "C-CB--A-", "A-B-C---", "D--C--A-", "B-9-8-7-"],
                key: 64, scale: [0, 1, 4, 5, 7, 8, 10], voice: lead, echo: 0,
                chords: [0: (40, 52, 59), 2: (41, 53, 60), 3: (40, 52, 59), 6: (38, 53, 57), 7: (41, 53, 60), 8: (45, 57, 64), 10: (40, 52, 59),
                         12: (41, 53, 60), 14: (38, 53, 57), 15: (40, 52, 59)],
                groove: Groove(bass: ["0..00.0.0..00.8.", "0..00.0.8.0.0.80"], riff: ["0120120121021012", "0120120123212101"], accents: "x..x..x.x..x..x.",
                               drums: ["k...s..k..k.s...", "k...s..k.kk.s..s", "k...s..k..k.s...", "k..ks..kttt.TTss"], hats: "hhHhhhHhhhHhhhHh"))
        case .boss:
            // Ten eighth notes in groups of three, three, two and two, so that it limps and hurries at once.
            return Sketch(bpm: 152, melody: [
                "7--8--9-8-", "7--9--B-A-", "C--B--A-8-", "9-8-7-----", "7--8--9-B-", "C--B--A-C-", "F--E--C-A-", "B--9--7---",
                "E-----D-C-", "B-----9---", "C--A--8-A-", "C--D--E-F-", "E--C--A-C-", "E---F-E-C-", "C-B-A-8-A-", "9-8-7-D-E-"],
                key: 62, scale: [0, 1, 4, 5, 7, 8, 11], voice: lead, echo: 0,
                chords: [0: (38, 50, 57), 2: (39, 51, 58), 3: (38, 50, 57), 5: (43, 50, 58), 6: (39, 51, 55), 7: (38, 50, 57), 10: (39, 51, 58),
                         12: (43, 50, 58), 14: (39, 51, 55), 15: (38, 50, 57)],
                groove: Groove(bass: ["0.00.00.00.00.080.08"], riff: ["01232101232101210323"], accents: "x..x..x..x..x...x...",
                               drums: ["k..k..s..k..k...s...", "k..k.ks..k..k.k.s..s", "k..k..s..k..k...s...", "k..k..s.ss..ttttTTss"],
                               hats: "hhHhhhhhHhhhhhHhhhHh"))
        }
    }

    /// Writes a sketch out as patterns, one for each bar.
    static func original(_ m: Mood) -> TrackerSong {
        let s = sketch(m)
        if let g = s.groove { return driven(s, g) }
        typealias Cell = TrackerSong.Cell
        let rows = s.melody[0].count * 2, total = rows * s.melody.count
        var song = TrackerSong(bpm: s.bpm, rows: rows, order: Array(s.melody.indices))
        song.instruments = [
            s.voice,
            .init(name: "Choir", wave: .triangle, volume: 8, attack: 1100, ring: 6, hold: 60, vibrato: 7),
            .init(name: "Drone", wave: .triangle, volume: 14, attack: 600, ring: 6, hold: 70),
            .init(name: "Drum", wave: .triangle, volume: 26, attack: 2, drum: (95, 38, 420)),
        ]
        if s.drums.contains(where: { $0.contains("d") }) {
            song.instruments.append(.init(name: "Drip", wave: .triangle, volume: 5, attack: 1, drum: (700, 1500, 70)))
        }
        // All bars in a row, because an echo may reach into the next one.
        var cells = [Cell](repeating: Cell(), count: total * TrackerSong.channels)
        func put(_ row: Int, _ channel: Int, _ c: Cell) { cells[row % total * TrackerSong.channels + channel] = c }
        for (bar, text) in s.melody.enumerated() {
            let start = bar * rows
            let drums = s.drums.isEmpty ? [] : Array(s.drums[bar % s.drums.count])
            if let c = s.chords[bar] {
                put(start, 4, Cell(note: c.low, instrument: 1))
                put(start, 5, Cell(note: c.high, instrument: 1))
                put(start, 2, Cell(note: c.bass > 0 ? c.bass : Cell.off, instrument: 2))
            }
            for (k, mark) in text.enumerated() {
                let row = start + k * 2
                if let note = s.note(mark) {
                    put(row, 0, Cell(note: note, instrument: 0))
                    put(row + s.echo, 1, Cell(note: note, instrument: 0, volume: 5))
                } else if mark == "." && k == 0 {
                    put(row, 0, Cell(note: Cell.off))
                }
                guard k < drums.count else { continue }
                switch drums[k] {
                case "k": put(row, 3, Cell(note: 60, instrument: 3))
                case "d": put(row, 3, Cell(note: 60, instrument: 4))
                default: break
                }
            }
        }
        let size = rows * TrackerSong.channels
        song.patterns = s.melody.indices.map { Array(cells[($0 * size)..<(($0 + 1) * size)]) }
        return song
    }

    /// The same with a groove. Melody, riff, bass, drums, hats, and one voice of the choir.
    private static func driven(_ s: Sketch, _ g: Groove) -> TrackerSong {
        typealias Cell = TrackerSong.Cell
        let rows = s.melody[0].count * 2
        var song = TrackerSong(bpm: s.bpm, rows: rows, order: Array(s.melody.indices))
        song.instruments = [s.voice] + g.band
        var chord = s.chords[0]!
        for (bar, text) in s.melody.enumerated() {
            var cells = [Cell](repeating: Cell(), count: rows * TrackerSong.channels)
            func put(_ row: Int, _ channel: Int, _ c: Cell) { cells[row * TrackerSong.channels + channel] = c }
            if let c = s.chords[bar] {
                chord = c
                put(0, 5, Cell(note: c.high, instrument: 3))
            }
            for (k, mark) in text.enumerated() {
                if let note = s.note(mark) { put(k * 2, 0, Cell(note: note, instrument: 0)) } else if mark == "." { put(k * 2, 0, Cell(note: Cell.off)) }
            }
            let tones = [chord.low, chord.high, chord.low + 12, chord.high + 12, chord.bass + 24]
            let accents = Array(g.accents), riff = Array(g.riff[bar % g.riff.count]), bass = Array(g.bass[bar % g.bass.count])
            let drums = Array(g.drums[bar % g.drums.count]), hats = Array(g.hats)
            for row in 0..<rows {
                if let k = riff[row].hexDigitValue { put(row, 1, Cell(note: tones[k], instrument: 1, volume: accents[row] == "x" ? 15 : 8)) }
                if bass[row] != "." { put(row, 2, Cell(note: chord.bass + (bass[row] == "8" ? 12 : bass[row] == "5" ? 7 : 0), instrument: 2)) }
                switch drums[row] {
                case "k": put(row, 3, Cell(note: 60, instrument: 4))
                case "s": put(row, 3, Cell(note: 60, instrument: 5))
                case "t": put(row, 3, Cell(note: 60, instrument: 6))
                case "T": put(row, 3, Cell(note: 60, instrument: 7))
                default: break
                }
                // A crash opens every eight bars.
                let crash = row == 0 && bar % 8 == 0 && g.band.count > 9
                if crash || hats[row] != "." { put(row, 4, Cell(note: 60, instrument: crash ? 10 : hats[row] == "H" ? 9 : 8)) }
            }
            song.patterns.append(cells)
        }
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
