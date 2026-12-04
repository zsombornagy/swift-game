/// What belongs to the player and not to a journey.
public struct Settings: Equatable, Sendable {
    /// 0 to 10.
    public internal(set) var music = 10, sound = 10
    public internal(set) var lowPoly = false
    /// The journey that was played last.
    public internal(set) var slot = 0
    public internal(set) var bindings = Bindings()

    private static let header = "emberwick-settings 1"

    init() {}

    /// Whatever is missing or makes no sense stays as it is in a new game.
    init(text: [UInt8]) {
        let lines = text.split(separator: 10).map { Theme.words($0) }
        guard let first = lines.first, first == Self.header.split(separator: " ").map({ String($0) }) else { return }
        func number(_ name: String, _ range: ClosedRange<Int>) -> Int? {
            guard let l = lines.first(where: { $0.count == 2 && $0[0] == name }), let n = Int(l[1]), range.contains(n) else { return nil }
            return n
        }
        music = number("music", 0...10) ?? music
        sound = number("sound", 0...10) ?? sound
        slot = number("journey", 1...Session.slotCount).map { $0 - 1 } ?? slot
        lowPoly = lines.contains(["look", "3d"])
        bindings = Bindings(lines: lines)
    }

    var text: [UInt8] {
        var out: [UInt8] = []
        func line(_ s: String) {
            out.append(contentsOf: s.utf8)
            out.append(10)
        }
        line(Self.header)
        line("music " + String(music))
        line("sound " + String(sound))
        line("look " + (lowPoly ? "3d" : "pixels"))
        line("journey " + String(slot + 1))
        bindings.write(line)
        return out
    }

    /// As loud as a step sounds to people, which is not how loud it is.
    static func gain(_ step: Int) -> Float { Float(step * step) / 100 }
}
