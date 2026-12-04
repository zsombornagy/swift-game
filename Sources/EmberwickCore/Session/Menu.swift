/// One page of the menu: what there is to choose from, and what is chosen. `Session` fills it and does what it says,
/// and `Interface` draws it and knows where everything is.
struct Menu: Equatable, Sendable {
    enum Page: Equatable, Sendable { case title, journeys, journey(Int), erase(Int), difficulty(Int), paused, options, keys(Bindings.Device) }

    enum Command: Equatable, Sendable {
        case open(Page), back
        /// Continues the journey in this slot.
        case play(Int)
        /// Starts one there.
        case start(Int, Difficulty)
        case erase(Int)
        case resume, leave, quit
        case music, sound, look, fullscreen
        case bind(Action), standardKeys
    }

    /// What a slot holds.
    enum Slot: Equatable, Sendable {
        case empty, journey(Journey)
        /// Not a save, or one from a later version.
        case unreadable
    }

    /// What stands beside the name.
    enum Value: Equatable, Sendable { case none, volume(Int), text(String), slot(Slot), keys([String?]), about(String) }

    struct Row: Equatable, Sendable {
        let label: String
        var value = Value.none
        let command: Command
        /// Whether it stands out because nothing does this any more.
        var lacks = false
    }

    let page: Page
    /// The journey that the page is about.
    var about: Slot?
    var rows: [Row] = []
    var choice = 0
    /// Which of the keys of an action.
    var column = 0
    /// The next key or button is for the chosen action.
    var listening = false

    /// What a finger or the mouse is on. `part` is the key of an action, or the step of a volume.
    struct Spot: Equatable { let row: Int; var part: Int? }
}

/// Turns what is held into single steps, which come again and again while it stays held.
struct Repeater: Sendable {
    private var before: Directions = []
    private var age = 0
    private static let patience = 24, pace = 6

    mutating func next(_ held: Directions) -> Directions {
        defer { before = held }
        guard held == before else {
            age = 0
            return held.subtracting(before)
        }
        age += 1
        // Going on to accept things would be dangerous.
        return age >= Self.patience && (age - Self.patience) % Self.pace == 0 ? held.intersection([.up, .down, .left, .right]) : []
    }
}
