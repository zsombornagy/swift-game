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

/// What one player wants in one step: what is held right now. The game derives
/// "just pressed" itself, so keyboards, pads and the autopilot all look alike.
///
/// This is all that the simulation ever learns from outside. Whoever has the seed and every `Input` has the whole game.
public struct Input: Equatable, Sendable {
    public var move: Vec2
    public var held: Buttons
    public init(move: Vec2 = .zero, held: Buttons = []) {
        self.move = move
        self.held = held
    }

    /// In four bytes, to be kept or sent: a signed byte each for x and y, and then the buttons.
    public var packed: UInt32 {
        func byte(_ v: Float) -> UInt32 { v.isFinite ? UInt32(UInt8(bitPattern: Int8((clamp(v, -1, 1) * 127).rounded()))) : 0 }
        return byte(move.x) | byte(move.y) << 8 | UInt32(held.rawValue) << 16
    }
    public init(packed: UInt32) {
        func value(_ b: UInt32) -> Float { max(-1, Float(Int8(bitPattern: UInt8(b & 255))) / 127) }
        self.init(move: Vec2(value(packed), value(packed >> 8)), held: Buttons(rawValue: UInt16(packed >> 16)))
    }
}
