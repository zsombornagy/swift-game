/// Which of the two looks is shown, and how they share the screen.
///
/// The title screen shows both, with a slanted seam between them, and more of the one that is chosen. When the journey begins,
/// the seam moves out of the way. The platform asks `shows` what to draw, and cuts the pixel art off at `Interface.seam`.
public struct Looks {
    public private(set) var lowPoly = false
    /// Whether there is anything to choose from. Not every browser can draw triangles.
    public private(set) var both = false
    /// How much of the view is pixel art, 0 to 1.
    private(set) var share: Float = 1

    public var shows: (pixels: Bool, triangles: Bool) { (share > 0, share < 1) }

    private func goal(_ phase: Phase) -> Float {
        phase == .title && both ? (lowPoly ? 0.36 : 0.64) : lowPoly ? 0 : 1
    }

    /// Both can be drawn, and this is the one to start with.
    public mutating func offer(lowPoly: Bool, _ phase: Phase) {
        self.lowPoly = lowPoly
        both = true
        share = goal(phase)
    }

    /// Triangles cannot be drawn, or not any more.
    public mutating func onlyPixels() { self = Looks() }

    /// The other one. On the title screen the seam glides there, and in the game it changes at once.
    public mutating func change(_ phase: Phase) {
        guard both else { return }
        lowPoly.toggle()
        if phase != .title { share = goal(phase) }
    }

    /// After every step of the game.
    public mutating func step(_ phase: Phase) {
        let to = goal(phase), way = to - share, stride = max(0.012, abs(way) * 0.09)
        share = abs(way) <= stride ? to : share + (way > 0 ? stride : -stride)
    }
}
