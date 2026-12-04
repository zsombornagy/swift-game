/// What a menu understands. It does not depend on the bindings alone, so that a menu can always be used to repair them.
struct Directions: OptionSet, Sendable {
    let rawValue: UInt8
    static let up = Directions(rawValue: 1), down = Directions(rawValue: 2), left = Directions(rawValue: 4), right = Directions(rawValue: 8)
    static let accept = Directions(rawValue: 16), back = Directions(rawValue: 32)
}

/// Every device there is, and who plays with it.
///
/// The platform tells what happens to keys, buttons and thumbs, as it happens. Once for every step of the game, `read` makes one
/// `Input` out of that for each seat. Nothing after it knows about devices.
public struct Controls: Sendable {
    public enum Kind: Int32, Sendable { case keyboard, pad, touch }

    /// Where somebody sits, and what is theirs.
    public struct Seat: Equatable, Sendable {
        public var keyboard: Bool
        public var touch: Bool
        /// Nil for every gamepad there is.
        public var pads: [Int]?
        /// What they used last, so that the texts name the right buttons.
        public internal(set) var uses: Kind

        public init(keyboard: Bool = true, touch: Bool = true, pads: [Int]? = nil, uses: Kind = .keyboard) {
            (self.keyboard, self.touch, self.pads, self.uses) = (keyboard, touch, pads, uses)
        }
        func has(pad: Int) -> Bool { pads.map { $0.contains(pad) } ?? true }
    }

    /// Keys or buttons of one device.
    private struct Held: Sendable {
        private var down: Set<UInt8> = []
        /// Went down since the last look, so that a press shorter than a step is never lost.
        private var fresh: Set<UInt8> = []
        /// Were meant for something else, and do not count until they are let go.
        private var stale: Set<UInt8> = []

        /// Returns whether it was not down already.
        mutating func press(_ k: UInt8) -> Bool {
            guard down.insert(k).inserted else { return false }
            fresh.insert(k)
            return true
        }
        mutating func release(_ k: UInt8) {
            down.remove(k)
            stale.remove(k)
        }
        mutating func releaseAll() { (down, fresh, stale) = ([], [], []) }
        mutating func ignore() { (stale, fresh) = (down, []) }
        mutating func take() -> Set<UInt8> {
            defer { fresh = [] }
            return down.union(fresh).subtracting(stale)
        }
    }

    private struct Pad: Sendable {
        let id: Int
        var held = Held()
        var stick = Vec2.zero
        /// The stick does not count until it was back in the middle.
        var stale = false
    }

    /// One player has everything, for now. With several, each needs one of these.
    public var seats = [Seat()]
    public var bindings = Bindings()
    private var keyboard = Held()
    private var pads: [Pad] = []
    private var thumbs = Input()
    /// From taps on the screen, for the next step.
    private var tapped: Buttons = []

    public init() {}

    static let dead: Float = 0.25

    // MARK: - What happens

    private mutating func used(_ kind: Kind, _ has: (Seat) -> Bool) {
        for k in seats.indices where has(seats[k]) && seats[k].uses != kind { seats[k].uses = kind }
    }

    /// Returns whether it was up before.
    @discardableResult
    mutating func press(key: UInt8) -> Bool {
        used(.keyboard) { $0.keyboard }
        return keyboard.press(key)
    }
    mutating func release(key: UInt8) { keyboard.release(key) }
    /// The window has lost the keyboard, and nobody will say when the keys go up.
    mutating func releaseKeys() { keyboard.releaseAll() }

    /// How a gamepad is now. A bit of `buttons` is a `PadButton`. Down is positive. Returns what went down.
    @discardableResult
    mutating func update(pad id: Int, buttons: UInt32, stick: Vec2) -> [UInt8] {
        let k = pads.firstIndex { $0.id == id } ?? pads.count
        if k == pads.count { pads.append(Pad(id: id)) }
        var pressed: [UInt8] = []
        for b in PadButton.allCases {
            if buttons >> UInt32(b.rawValue) & 1 != 0 {
                if pads[k].held.press(b.rawValue) { pressed.append(b.rawValue) }
            } else {
                pads[k].held.release(b.rawValue)
            }
        }
        // Without a number, such as from a broken driver, it would spoil the whole game.
        pads[k].stick = stick.x.isFinite && stick.y.isFinite ? stick : .zero
        let pushed = pads[k].stick.length > Self.dead
        if !pushed { pads[k].stale = false }
        if pushed || !pressed.isEmpty { used(.pad) { $0.has(pad: id) } }
        return pressed
    }
    mutating func remove(pad id: Int) { pads.removeAll { $0.id == id } }
    var hasPad: Bool { !pads.isEmpty }

    /// The thumbs on the screen, as they are now.
    mutating func update(thumbs: Input) { self.thumbs = thumbs }
    mutating func touched() { used(.touch) { $0.touch } }
    /// Something on the screen was tapped that stands for this button.
    mutating func tap(_ b: Buttons) { tapped.formUnion(b) }

    /// What is held now was meant for something else, such as a menu that has just closed.
    mutating func ignoreHeld() {
        keyboard.ignore()
        for k in pads.indices {
            pads[k].held.ignore()
            pads[k].stale = pads[k].stick.length > Self.dead
        }
        tapped = []
    }

    // MARK: - What it means

    /// Once for every step, for every seat.
    mutating func read() -> [(input: Input, menu: Directions)] {
        let keys = keyboard.take()
        var held: [(id: Int, buttons: Set<UInt8>, stick: Vec2)] = []
        for k in pads.indices { held.append((pads[k].id, pads[k].held.take(), pads[k].stale ? .zero : pads[k].stick)) }
        let tapped = tapped
        self.tapped = []
        return seats.map { seat in
            var input = Input(), menu: Directions = []
            if seat.keyboard { read(keys, &input, &menu) }
            for p in held where seat.has(pad: p.id) { read(p.buttons, p.stick, &input, &menu) }
            if seat.touch {
                if thumbs.move != .zero { input.move = thumbs.move }
                input.held.formUnion(thumbs.held.union(tapped))
            }
            // As everybody else would get it.
            return (Input(packed: input.packed), menu)
        }
    }

    private func read(_ keys: Set<UInt8>, _ input: inout Input, _ menu: inout Directions) {
        var way = Vec2.zero, walks: Directions = []
        for k in keys {
            let a = bindings.action(k, .keyboard)
            switch a {
            case .up: walks.insert(.up)
            case .down: walks.insert(.down)
            case .left: walks.insert(.left)
            case .right: walks.insert(.right)
            default: if let a { input.held.formUnion(a.button) }
            }
            switch k {
            case Key.up: menu.insert(.up)
            case Key.down: menu.insert(.down)
            case Key.left: menu.insert(.left)
            case Key.right: menu.insert(.right)
            case Key.enter, Key.keypadEnter:
                menu.insert(.accept)
                input.held.insert(.confirm)
            case Key.space: menu.insert(.accept)
            case Key.escape:
                menu.insert(.back)
                input.held.insert(.pause)
            case Key.backspace: menu.insert(.back)
            default:
                switch a {
                case .up: menu.insert(.up)
                case .down: menu.insert(.down)
                case .left: menu.insert(.left)
                case .right: menu.insert(.right)
                case .attack, .interact: menu.insert(.accept)
                case .roll, .pause: menu.insert(.back)
                case .drink, .map, .look, .mute, .fullscreen, nil: break
                }
            }
        }
        way.x = (walks.contains(.right) ? 1 : 0) - (walks.contains(.left) ? 1 : 0)
        way.y = (walks.contains(.down) ? 1 : 0) - (walks.contains(.up) ? 1 : 0)
        if way != .zero { input.move = way }
    }

    private func read(_ buttons: Set<UInt8>, _ stick: Vec2, _ input: inout Input, _ menu: inout Directions) {
        var cross = Vec2.zero
        for b in buttons {
            if let a = bindings.action(b, .pad) { input.held.formUnion(a.button) }
            switch PadButton(rawValue: b) {
            case .up: cross.y -= 1
            case .down: cross.y += 1
            case .left: cross.x -= 1
            case .right: cross.x += 1
            case .a: menu.insert(.accept)
            case .b: menu.insert(.back)
            case .start:
                menu.insert(.back)
                input.held.insert(.pause)
            default: break
            }
        }
        let way = cross != .zero ? cross : stick.length > Self.dead ? stick : .zero
        if way != .zero { input.move = way }
        if way.y < -0.5 { menu.insert(.up) }
        if way.y > 0.5 { menu.insert(.down) }
        if way.x < -0.5 { menu.insert(.left) }
        if way.x > 0.5 { menu.insert(.right) }
    }
}
