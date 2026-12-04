/// What the texts call the keys, for whatever the player touched last and whatever they chose to use.
struct KeyNames {
    let kind: Controls.Kind
    let go: String, look: String
    /// On the sign over whatever can be used. A finger has a button for that, which comes and goes with the sign.
    let talk: String
    /// Next to the flasks.
    let potion: String
    /// The same in what people say.
    let drink: String
    let answers: String, closeMap: String
    /// Below the title.
    let summary: String
    /// For the pause screen.
    let all: [(key: String, what: String)]

    /// `labels` is what is printed on the keys, where that is known and not as on an American keyboard.
    init(_ kind: Controls.Kind = .keyboard, _ bindings: Bindings = Bindings(), labels: [UInt8: String] = [:]) {
        self.kind = kind
        guard kind != .touch else {
            (go, look, talk, potion, drink, answers, closeMap) = ("Tap", "<>", "", "", "Tap the flask", "", "Tap to close")
            summary = "Move with your left thumb, fight with your right"
            all = [("Left thumb", "Move"), ("Sword", "Swing, or hold to spin"), ("Arrows", "Roll, brief invulnerability"), ("Flask", "Drink a potion"),
                   ("Bubble", "Talk, read, open"), ("Half circle", "Pixel art / 3D")]
            return
        }
        let device: Bindings.Device = kind == .pad ? .pad : .keyboard
        func names(_ a: Action) -> [String] { bindings.codes(a, device).compactMap { $0.map { Self.name($0, device, labels) } } }
        func first(_ a: Action) -> String { names(a).first ?? "-" }
        /// The first two, where there is room.
        func both(_ a: Action) -> String {
            let n = names(a)
            return n.count < 2 ? n.first ?? "-" : n[0] + " / " + n[1]
        }
        let walk: String, steps: String
        if kind == .pad {
            (walk, steps) = ("Stick", "Stick / D-pad")
        } else {
            let ways = [Action.up, .left, .down, .right]
            func together(_ k: Int) -> String? {
                let codes = ways.map { bindings.codes($0, .keyboard)[k] }
                if codes == [Key.up, Key.left, Key.down, Key.right] { return "Arrows" }
                let n = codes.compactMap { $0.map { Self.name($0, .keyboard, labels) } }
                let gap = n.allSatisfy { $0.utf8.count == 1 } ? "" : " "
                return n.count < 4 ? nil : n[0] + gap + n[1] + gap + n[2] + gap + n[3]
            }
            walk = together(0) ?? together(1) ?? "Keys"
            let other = together(1) ?? ""
            steps = other.isEmpty || other == walk || walk.utf8.count + other.utf8.count > 12 ? walk : walk + " / " + other
        }
        go = kind == .pad ? "Press " + first(.interact) : "Press Enter"
        look = first(.look)
        talk = first(.interact)
        potion = first(.drink)
        drink = first(.drink)
        answers = first(.interact) + "  Yes     " + first(.roll) + "  No"
        closeMap = first(.map) + "  Close"
        summary = walk + " move   " + first(.attack) + " sword   " + first(.roll) + " roll   " + first(.drink) + " potion   " + first(.interact) + " talk   "
            + first(.map) + " map"
        var rows: [(key: String, what: String)] = [(steps, "Move"), (both(.attack), "Swing, or hold to spin"), (both(.roll), "Roll, brief invulnerability"), (both(.drink), "Drink a potion"),
                    (both(.interact), "Talk, read, open"), (both(.map), "Map"), (both(.look), "Pixel art / 3D")]
        if kind == .keyboard { rows.append((first(.fullscreen) + " / " + first(.mute), "Fullscreen / Mute")) }
        all = rows
    }

    static func name(_ code: UInt8, _ device: Bindings.Device, _ labels: [UInt8: String]) -> String {
        (device == .keyboard ? labels[code] : nil) ?? device.name(of: code) ?? "?"
    }

    /// '@' stands for the key to drink with in what people say.
    func fill(_ text: String) -> String {
        var out = ""
        for c in text { if c == "@" { out += drink } else { out.append(c) } }
        return out
    }
}
