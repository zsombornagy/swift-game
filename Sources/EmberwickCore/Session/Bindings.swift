/// What a key or a button can be for.
public enum Action: Int, CaseIterable, Sendable {
    case up, down, left, right, attack, roll, interact, drink, map, pause, look, mute, fullscreen

    /// In the settings file. Never change these.
    var name: String {
        switch self {
        case .up: "up"
        case .down: "down"
        case .left: "left"
        case .right: "right"
        case .attack: "attack"
        case .roll: "roll"
        case .interact: "interact"
        case .drink: "drink"
        case .map: "map"
        case .pause: "pause"
        case .look: "look"
        case .mute: "mute"
        case .fullscreen: "fullscreen"
        }
    }

    /// On the screen.
    var label: String {
        switch self {
        case .up: "Walk up"
        case .down: "Walk down"
        case .left: "Walk left"
        case .right: "Walk right"
        case .attack: "Sword"
        case .roll: "Roll"
        case .interact: "Talk, read, open"
        case .drink: "Drink a potion"
        case .map: "Map"
        case .pause: "Pause"
        case .look: "Pixel art / 3D"
        case .mute: "Mute"
        case .fullscreen: "Fullscreen"
        }
    }

    /// What the simulation gets. The rest is not its business.
    var button: Buttons {
        switch self {
        case .attack: .attack
        case .roll: .roll
        case .interact: .interact
        case .drink: .drink
        case .map: .map
        case .pause: .pause
        case .up, .down, .left, .right, .look, .mute, .fullscreen: []
        }
    }
}

/// A key by its place on the keyboard, and not by what is printed on it. The numbers are those of USB, which SDL and the iPhone
/// use as well. `docs/emberwick.js` translates the names that browsers have.
public enum Key {
    static let enter: UInt8 = 40, escape: UInt8 = 41, backspace: UInt8 = 42, space: UInt8 = 44, keypadEnter: UInt8 = 88
    static let right: UInt8 = 79, left: UInt8 = 80, down: UInt8 = 81, up: UInt8 = 82
    /// 1 to 9 are in a row, and 0 comes after them.
    static let digits: ClosedRange<UInt8> = 30...39

    /// On an American keyboard. Nil for what no action can have.
    static func name(_ k: UInt8) -> String? {
        switch k {
        case 4...29: String(UnicodeScalar(UInt8(65 + k - 4)))
        case digits: String((k - 29) % 10)
        case backspace: "Bksp"
        case 43: "Tab"
        case space: "Space"
        case 45: "-"
        case 46: "="
        case 47: "["
        case 48: "]"
        case 49, 50: "\\"
        case 51: ";"
        case 52: "'"
        case 53: "`"
        case 54: ","
        case 55: "."
        case 56: "/"
        case 57: "Caps"
        case 73: "Ins"
        case 74: "Home"
        case 75: "PgUp"
        case 76: "Del"
        case 77: "End"
        case 78: "PgDn"
        case right: "Right"
        case left: "Left"
        case down: "Down"
        case up: "Up"
        case 84: "Num /"
        case 85: "Num *"
        case 86: "Num -"
        case 87: "Num +"
        case 89...98: "Num " + String((k - 88) % 10)
        case 99: "Num ."
        case 100: "<"
        case 224: "Ctrl"
        case 225: "Shift"
        case 226: "Alt"
        case 228: "R Ctrl"
        case 229: "R Shift"
        case 230: "R Alt"
        default: nil
        }
    }
}

/// A button of a gamepad. The numbers are those of SDL, with the two triggers after them.
public enum PadButton: UInt8, CaseIterable, Sendable {
    case a = 0, b, x, y, back
    case start = 6, leftStick, rightStick, leftShoulder, rightShoulder, up, down, left, right, leftTrigger, rightTrigger

    /// Nil for what no action can have: the cross always walks, and Start always pauses.
    static func name(_ b: UInt8) -> String? {
        switch PadButton(rawValue: b) {
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .back: "Back"
        case .leftStick: "LS"
        case .rightStick: "RS"
        case .leftShoulder: "LB"
        case .rightShoulder: "RB"
        case .leftTrigger: "LT"
        case .rightTrigger: "RT"
        case .start, .up, .down, .left, .right, nil: nil
        }
    }
}

/// Which keys and buttons do what. An action can have several, and each of them does one thing.
///
/// Escape, Enter, Start, the sticks and the cross are not in here. They always work, so that nobody can lock themselves out.
public struct Bindings: Equatable, Sendable {
    public enum Device: Int, CaseIterable, Sendable {
        case keyboard, pad

        /// What can be changed.
        var actions: [Action] {
            switch self {
            case .keyboard: Action.allCases
            case .pad: [.attack, .roll, .interact, .drink, .map, .look, .mute, .fullscreen]
            }
        }
        /// How many keys an action can have.
        var columns: Int { self == .keyboard ? 3 : 2 }
        /// In the settings file.
        var name: String { self == .keyboard ? "key" : "pad" }
        func name(of code: UInt8) -> String? { self == .keyboard ? Key.name(code) : PadButton.name(code) }

        func usuallyHas(_ a: Action) -> Bool { !standard(a).isEmpty }

        fileprivate func standard(_ a: Action) -> [UInt8] {
            switch (self, a) {
            case (.keyboard, .up): [26, Key.up]
            case (.keyboard, .down): [22, Key.down]
            case (.keyboard, .left): [4, Key.left]
            case (.keyboard, .right): [7, Key.right]
            case (.keyboard, .attack): [13, Key.space, 27]  // J, X
            case (.keyboard, .roll): [14, 225, 6]  // K, C
            case (.keyboard, .interact): [8]
            case (.keyboard, .drink): [20]
            case (.keyboard, .map): [16, 43]
            case (.keyboard, .pause): [19]
            case (.keyboard, .look): [25]
            case (.keyboard, .mute): [17]
            case (.keyboard, .fullscreen): [9]
            case (.pad, .attack): [PadButton.x.rawValue]
            case (.pad, .roll): [PadButton.b.rawValue]
            case (.pad, .interact): [PadButton.a.rawValue]
            case (.pad, .drink): [PadButton.y.rawValue]
            case (.pad, .map): [PadButton.back.rawValue]
            case (.pad, .look): [PadButton.rightShoulder.rawValue]
            case (.pad, _): []
            }
        }
    }

    /// By device, action and column.
    private var table: [[[UInt8?]]]

    public init() {
        table = Device.allCases.map { d in
            Action.allCases.map { a in
                let codes = d.standard(a)
                return (0..<d.columns).map { $0 < codes.count ? codes[$0] : nil }
            }
        }
    }

    func codes(_ a: Action, _ d: Device) -> [UInt8?] { table[d.rawValue][a.rawValue] }

    func action(_ code: UInt8, _ d: Device) -> Action? {
        Action.allCases.first { table[d.rawValue][$0.rawValue].contains(code) }
    }

    /// Whoever had this key gets the one that was here before.
    mutating func bind(_ code: UInt8, to a: Action, column: Int, _ d: Device) {
        let before = table[d.rawValue][a.rawValue][column]
        if let other = action(code, d), let c = codes(other, d).firstIndex(of: code) { table[d.rawValue][other.rawValue][c] = before }
        table[d.rawValue][a.rawValue][column] = code
    }

    mutating func reset(_ d: Device) { table[d.rawValue] = Bindings().table[d.rawValue] }

    // MARK: - As text

    /// Only what is different, so that whoever changed nothing gets what a later version thinks is best.
    func write(_ line: (String) -> Void) {
        let standard = Bindings()
        for d in Device.allCases {
            for a in d.actions where codes(a, d) != standard.codes(a, d) {
                line(d.name + " " + a.name + codes(a, d).reduce("") { $0 + " " + ($1.map { String($0) } ?? "-") })
            }
        }
    }

    /// `lines` are those of the settings, as words. What makes no sense is left out.
    init(lines: [[String]]) {
        self.init()
        for d in Device.allCases {
            var taken: Set<UInt8> = [], chosen: [Action] = []
            for w in lines where w.count >= 2 && w[0] == d.name {
                guard let a = d.actions.first(where: { $0.name == w[1] }), !chosen.contains(a) else { continue }
                chosen.append(a)
                table[d.rawValue][a.rawValue] = (0..<d.columns).map { k in
                    guard k + 2 < w.count, let code = UInt8(w[k + 2]), d.name(of: code) != nil, taken.insert(code).inserted else { return nil }
                    return code
                }
            }
            for a in d.actions where !chosen.contains(a) {
                table[d.rawValue][a.rawValue] = table[d.rawValue][a.rawValue].map { $0.flatMap { taken.contains($0) ? nil : $0 } }
            }
        }
    }
}
