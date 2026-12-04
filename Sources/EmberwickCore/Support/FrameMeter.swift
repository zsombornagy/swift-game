/// How many frames a second are shown, and how many it would be if all of them took as long as the slowest lately.
/// An average hides the short hitches that can be felt.
public struct FrameMeter: Sendable {
    /// How long, in milliseconds, the average covers and the slowest frame is remembered.
    static let window: Float = 500, memory: Float = 3000

    public private(set) var current = 0, low = 0
    /// There were fewer than 50 frames a second for a while. It stays like that, since whatever follows from it would otherwise go back and forth.
    public private(set) var slow = false
    private var slowWindows = 0
    private var shown = 0, elapsed: Float = 0
    /// The slowest frame of each past window, newest last.
    private var slowest: [Float] = []
    private var slowestNow: Float = 0

    public init() {}

    /// Call once for every frame, with the time since the one before. Pauses of more than two seconds are
    /// a hidden window, not a slow game.
    public mutating func add(milliseconds ms: Float) {
        guard ms > 0, ms < 2000 else { return }
        shown += 1
        elapsed += ms
        slowestNow = max(slowestNow, ms)
        if elapsed >= Self.window {
            current = Int((Float(shown) * 1000 / elapsed).rounded())
            slowWindows = current < 50 ? slowWindows + 1 : 0
            if slowWindows * Int(Self.window) >= Int(Self.memory) { slow = true }
            slowest.append(slowestNow)
            if slowest.count > Int(Self.memory / Self.window) { slowest.removeFirst() }
            (shown, elapsed, slowestNow) = (0, 0, 0)
        }
        // A hitch shows at once, and not only when the window is over.
        guard current > 0 else { return }
        low = min(current, Int((1000 / max(slowestNow, slowest.max() ?? ms)).rounded()))
    }
}
