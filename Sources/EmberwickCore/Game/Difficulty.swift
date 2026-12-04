/// How hard a journey is. It is chosen once, when the journey begins, and the island is the same whatever it is.
///
/// Normal is the game that all numbers were tuned on. The others change only what is in here.
public enum Difficulty: Int, CaseIterable, Sendable {
    // Saves keep these numbers.
    case normal, hard, nightmare

    var label: String { ["Normal", "Hard", "Nightmare"][rawValue] }
    var about: String {
        ["For a first journey", "More monsters, and they are quicker", "Shrines and the king hit harder, too"][rawValue]
    }

    /// How long monsters take to wind up and to rest, compared to normal. It is all the warning there is.
    var pace: Float { [1, 0.8, 0.7][rawValue] }
    func hurried(_ steps: Int) -> Int { Int((Float(steps) * pace).rounded()) }
    /// How fast bolts and orbs fly, compared to normal.
    var boltSpeed: Float { [1, 1.15, 1.3][rawValue] }
    /// So many more in every wave of a shrine, and around a guarded chest.
    var crowd: Int { rawValue }
    /// In half hearts, on top of what a hit costs in a shrine or from the king, once there is an ember. In the wild or before that,
    /// it would keep people from ever earning a better sword.
    var harm: Int { self == .nightmare ? 1 : 0 }
    var kingHP: Int { [220, 300, 380][rawValue] }
    /// In tiles, between the monsters that lurk beside the paths. Normally there are hardly any. With more of them than this, the way
    /// back after every death gets tedious, and not harder.
    var lurkers: Float? { self == .normal ? nil : 14 }
}
