import Foundation

struct Options {
    var seed: UInt64 = 7
    var demo = false
    var mute = false
    var headlessDir: String?
    var frames = 600
    var every = 60

    static let usage = """
    Emberwick

      --seed N         Generate world N (default 7)
      --random         Generate a random world
      --demo           Let the autopilot play
      --mute           Start without sound (N toggles in game)

    Headless capture, no window needed:
      --capture DIR    Autopilot plays; save frames to DIR as BMP
      --frames N       Simulate N frames (default 600)
      --every N        Save every Nth frame (default 60)
    """

    init(_ args: [String]) {
        var it = args.makeIterator()
        func fail(_ message: String) -> Never {
            FileHandle.standardError.write(Data("\(message)\n\n\(Self.usage)\n".utf8))
            exit(2)
        }
        func number(_ flag: String) -> Int {
            guard let v = it.next().flatMap(Int.init), v >= 0 else { fail("\(flag) needs a non-negative number") }
            return v
        }
        while let a = it.next() {
            switch a {
            case "--seed": seed = UInt64(number(a))
            case "--random": seed = UInt64.random(in: 1...999_999)
            case "--demo": demo = true
            case "--mute": mute = true
            case "--frames": frames = number(a)
            case "--every": every = max(1, number(a))
            case "--capture":
                guard let d = it.next() else { fail("--capture needs a directory") }
                headlessDir = d
            case "-h", "--help": print(Self.usage); exit(0)
            default: fail("Unknown option \(a)")
            }
        }
    }
}
