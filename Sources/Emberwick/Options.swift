import EmberwickCore

struct Options {
    /// Nil for a random one.
    var seed: UInt64?
    var size: Int?
    var demo = false
    var mute = false
    var cheats = false
    var lowPoly = false
    var headlessDir: String?
    var frames = 600
    var every = 60
    var themes: [String] = []
    var exportTheme = false

    static let usage = """
    Emberwick

      --seed N         Play island N (default: a random one)
      --size N         Width of the map in tiles, 112 to 512 (default 512)
      --demo           Let the autopilot play
      --3d             Start in low-poly 3D
      --cheats         Number keys jump around the game; the pause screen lists them
      --theme FILE     Change the look and the music. Repeat it to layer several; the last one wins
      --export-theme   Print the game's own colors, drawings and songs as a theme
      --mute           Start without sound
      --version        Print the version

    Headless capture, no window needed (but OpenGL with --3d):
      --capture DIR    Autopilot plays; save frames to DIR as BMP
      --frames N       Simulate N frames (default 600)
      --every N        Save every Nth frame (default 60)
    """

    init(_ args: [String]) {
        var it = args.makeIterator()
        func fail(_ message: String) -> Never {
            complain("\(message)\n\n\(Self.usage)")
            leave(2)
        }
        func number(_ flag: String) -> Int {
            guard let v = it.next().flatMap(Int.init), v >= 0 else { fail("\(flag) needs a non-negative number") }
            return v
        }
        while let a = it.next() {
            switch a {
            case "--seed": seed = UInt64(number(a))
            case "--size": size = number(a)
            case "--demo": demo = true
            case "--mute": mute = true
            case "--cheats": cheats = true
            case "--3d": lowPoly = true
            case "--theme":
                guard let f = it.next() else { fail("--theme needs a file") }
                themes.append(f)
            case "--export-theme": exportTheme = true
            case "--frames": frames = number(a)
            case "--every": every = max(1, number(a))
            case "--capture":
                guard let d = it.next() else { fail("--capture needs a directory") }
                headlessDir = d
            case "--version": print(version); leave(0)
            case "-h", "--help": print(Self.usage); leave(0)
            default: fail("Unknown option \(a)")
            }
        }
    }
}
