/// A song as a tracker has it: patterns of notes on a few channels, and the order to play them in.
struct TrackerSong {
    struct Instrument {
        var name = "Instrument"
        var wave = Synth.Wave.pulse(0.25)
        /// Percent.
        var volume = 12
        /// Milliseconds until it is at its loudest.
        var attack = 5
        /// How many rows it sounds on after the next note starts.
        var ring = 0
        /// Percent. At 0 a note fades from the start, at 100 it keeps its volume to the end.
        var hold = 0
        /// Hundredths of a semitone.
        var vibrato = 0
        /// A drum always sounds the same: it goes from one frequency to another, in Hz, over so many milliseconds.
        var drum: (from: Int, to: Int, ms: Int)?
    }

    struct Cell {
        static let empty = -1, off = -2
        /// A MIDI number, or one of the two above.
        var note = Cell.empty
        var instrument = 0
        /// 0 to 15.
        var volume = 15
    }

    static let channels = 6, maxInstruments = 15, maxPatterns = 99, maxOrder = 256

    var bpm = 100
    /// Rows in a pattern. Four of them are a beat, so 16 make a bar of four beats and 12 a waltz.
    var rows = 16
    /// Indices into `patterns`.
    var order: [Int] = []
    var instruments: [Instrument] = []
    /// Row by row, `channels` cells in each.
    var patterns: [[Cell]] = []

    /// What keeps it from being played, if anything.
    var problem: String? {
        if patterns.isEmpty { return "the song has no patterns" }
        if order.isEmpty { return "the song has no order" }
        if order.contains(where: { $0 >= patterns.count }) { return "the order names a pattern that is not there" }
        for (i, p) in patterns.enumerated() {
            if p.count != rows * Self.channels { return "pattern " + String(i + 1) + " should have " + String(rows) + " rows" }
            if p.contains(where: { $0.note >= 0 && $0.instrument >= instruments.count }) {
                return "pattern " + String(i + 1) + " uses an instrument that is not there"
            }
        }
        return nil
    }

    // MARK: - Playing

    func cell(_ position: Int, _ row: Int, _ channel: Int) -> Cell { patterns[order[position]][row * Self.channels + channel] }

    /// How many rows a note lasts: until something else happens on its channel.
    func length(_ position: Int, _ row: Int, _ channel: Int, looping: Bool) -> Int {
        var p = position, r = row, n = 0
        repeat {
            n += 1
            r += 1
            if r == rows { r = 0; if !looping { p = (p + 1) % order.count } }
        } while n < 64 && cell(p, r, channel).note == Cell.empty
        return n
    }

    static func voice(_ i: Instrument, note: Int, rows: Int, rowSamples: Int, volume: Int) -> Synth.Voice {
        func samples(_ ms: Int) -> Int { ms * Synth.sampleRate / 1000 }
        let loud = Float(i.volume) / 100 * Float(volume) / 15
        if let d = i.drum {
            return Synth.Voice(wave: i.wave, freq: Float(d.from), freqEnd: Float(d.to), duration: max(1, samples(d.ms)), volume: loud, attack: max(1, samples(i.attack)), music: true)
        }
        let hz: Float = 440 * pow(2, Float(note - 69) / 12)
        return Synth.Voice(wave: i.wave, freq: hz, freqEnd: hz, duration: rowSamples * (rows + i.ring), volume: loud, attack: max(1, samples(i.attack)),
                           hold: Float(i.hold) / 100, vibrato: Float(i.vibrato) / 100, music: true)
    }

    // MARK: - As text

    static let waves: [(name: String, wave: Synth.Wave)] = [
        ("pulse12", .pulse(0.125)), ("pulse25", .pulse(0.25)), ("pulse50", .pulse(0.5)), ("triangle", .triangle), ("saw", .saw), ("noise", .noise),
    ]
    private static let noteNames = ["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"]
    private static let hex = Array("0123456789ABCDEF".utf8)

    /// Reads one line and returns what is wrong with it, if anything.
    mutating func read(_ line: ArraySlice<UInt8>) -> String? {
        let w = Theme.words(line)
        func number(_ s: String, _ range: ClosedRange<Int>) -> Int? { Int(s).flatMap { range.contains($0) ? $0 : nil } }
        switch w[0] {
        case "bpm":
            guard w.count == 2, let n = number(w[1], 30...300) else { return "bpm goes from 30 to 300" }
            bpm = n
        case "rows":
            guard w.count == 2, let n = number(w[1], 4...64) else { return "rows goes from 4 to 64" }
            rows = n
        case "order":
            for s in w.dropFirst() {
                guard let n = number(s, 1...Self.maxPatterns), order.count < Self.maxOrder else { return "the order is a list of up to 256 pattern numbers" }
                order.append(n - 1)
            }
        case "instrument":
            guard instruments.count < Self.maxInstruments else { return "a song has at most 15 instruments" }
            guard w.count >= 4, number(w[1], 1...Self.maxInstruments) == instruments.count + 1 else {
                return "this should look like: instrument " + String(instruments.count + 1) + " Lead pulse25 volume=12"
            }
            guard let wave = Self.waves.first(where: { $0.name == w[3] }) else { return w[3] + " is not a wave" }
            var i = Instrument(name: w[2], wave: wave.wave), drum = (from: 0, to: 0, ms: 0)
            for s in w.dropFirst(4) {
                let pair = s.utf8.split(separator: UInt8(ascii: "=")).map { String(decoding: Array($0), as: UTF8.self) }
                guard pair.count == 2, let n = number(pair[1], 0...20000) else { return s + " is not a setting" }
                switch pair[0] {
                case "volume": i.volume = min(n, 100)
                case "attack": i.attack = min(n, 2000)
                case "ring": i.ring = min(n, 64)
                case "hold": i.hold = min(n, 100)
                case "vibrato": i.vibrato = min(n, 200)
                case "from": drum.from = n
                case "to": drum.to = n
                case "ms": drum.ms = min(n, 5000)
                default: return "instruments have no " + pair[0]
                }
            }
            if drum.ms > 0 { i.drum = drum }
            instruments.append(i)
        case "pattern":
            guard w.count == 2, number(w[1], 1...Self.maxPatterns) == patterns.count + 1 else { return "pattern " + String(patterns.count + 1) + " should come next" }
            patterns.append([])
        default:
            guard !patterns.isEmpty else { return "\"" + w[0] + "\" means nothing in a song" }
            guard w.count == Self.channels else { return "a row has " + String(Self.channels) + " notes" }
            for s in w {
                guard let c = Self.cell(Array(s.utf8)) else { return s + " is not a note. One looks like C-41F: note, octave, instrument, volume" }
                patterns[patterns.count - 1].append(c)
            }
        }
        return nil
    }

    private static func cell(_ t: [UInt8]) -> Cell? {
        guard t.count == 5 else { return nil }
        if t[0] == UInt8(ascii: ".") { return Cell() }
        if t[0] == UInt8(ascii: "=") { return Cell(note: Cell.off) }
        guard let pitch = noteNames.firstIndex(where: { Array($0.utf8) == [t[0], t[1]] }), t[2] >= 48, t[2] <= 57,
              let instrument = hex.firstIndex(of: t[3]), instrument > 0,
              let volume = t[4] == UInt8(ascii: ".") ? 15 : hex.firstIndex(of: t[4]) else { return nil }
        // C-4 is middle C, which is MIDI note 60.
        return Cell(note: pitch + (Int(t[2]) - 48 + 1) * 12, instrument: instrument - 1, volume: volume)
    }

    private static func text(_ c: Cell) -> String {
        if c.note == Cell.empty { return "....." }
        if c.note == Cell.off { return "==..." }
        return noteNames[c.note % 12] + String(c.note / 12 - 1) + String(decoding: [hex[c.instrument + 1], c.volume == 15 ? 46 : hex[c.volume]], as: UTF8.self)
    }

    var lines: [String] {
        var out = ["bpm " + String(bpm), "rows " + String(rows)]
        var all = "order"
        for p in order { all += " " + String(p + 1) }
        out.append(all)
        for (k, i) in instruments.enumerated() {
            var l = "instrument " + String(k + 1) + " " + i.name + " " + Self.name(of: i.wave) + " volume=" + String(i.volume) + " attack=" + String(i.attack)
            if let d = i.drum {
                l += " from=" + String(d.from) + " to=" + String(d.to) + " ms=" + String(d.ms)
            } else {
                l += " ring=" + String(i.ring) + " hold=" + String(i.hold) + " vibrato=" + String(i.vibrato)
            }
            out.append(l)
        }
        for (k, p) in patterns.enumerated() {
            out.append("pattern " + String(k + 1))
            for r in 0..<rows {
                var l = ""
                for c in 0..<Self.channels { l += (c > 0 ? " " : "") + Self.text(p[r * Self.channels + c]) }
                out.append(l)
            }
        }
        return out
    }

    private static func name(of wave: Synth.Wave) -> String {
        switch wave {
        case .pulse(let duty): duty < 0.2 ? "pulse12" : duty < 0.4 ? "pulse25" : "pulse50"
        case .triangle: "triangle"
        case .saw: "saw"
        case .noise: "noise"
        }
    }
}

/// Plays one song over and over, for the music page. It is the synthesizer of the game, so it sounds the same there.
public struct Jukebox {
    private var synth = Synth()
    public init() {}

    /// Reads the lines of a song, without its name, and returns what is wrong with it. A song that is playing carries on with the new notes.
    public mutating func load(_ text: [UInt8]) -> String? {
        var song = TrackerSong()
        for line in text.split(separator: 10) { if let problem = song.read(line) { return problem } }
        if let problem = song.problem { return problem }
        synth.music.fixed = song
        return nil
    }

    public mutating func play(position: Int, row: Int, looping: Bool) { synth.music.start(position: position, row: row, looping: looping) }
    public mutating func stop() { synth.music.stopped = true }

    /// Plays one note now.
    public mutating func audition(note: Int, instrument: Int) {
        guard let s = synth.music.fixed, s.instruments.indices.contains(instrument) else { return }
        synth.play(TrackerSong.voice(s.instruments[instrument], note: note, rows: 4, rowSamples: Music.rowSamples(s), volume: 15))
    }

    /// The row that sounded last, counted in rows from the start of the song, or -1 when nothing plays.
    public var place: Int { synth.music.stopped ? -1 : synth.music.sounding }

    public mutating func render(_ count: Int) -> [Float] { synth.render(count) }
}
