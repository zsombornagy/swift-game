public struct Buttons: OptionSet, Sendable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
    public static let attack = Buttons(rawValue: 1)
    public static let roll = Buttons(rawValue: 2)
    public static let interact = Buttons(rawValue: 4)
    public static let map = Buttons(rawValue: 8)
    public static let pause = Buttons(rawValue: 16)
    public static let confirm = Buttons(rawValue: 32)
    public static let drink = Buttons(rawValue: 64)
}

/// One frame of player intent: what is held right now. The game derives
/// "just pressed" itself, so keyboards, pads and the autopilot all look alike.
public struct Input: Sendable {
    public var move: Vec2
    public var held: Buttons
    public init(move: Vec2 = .zero, held: Buttons = []) {
        self.move = move
        self.held = held
    }
}
