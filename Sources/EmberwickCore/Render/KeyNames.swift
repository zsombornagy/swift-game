/// What the texts call the keys, for whatever the player touched last.
struct KeyNames {
    let begin: String, go: String, look: String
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

    static let keyboard = KeyNames(
        begin: "Press Enter", go: "Press Enter", look: "V", talk: "E", potion: "Q", drink: "Q", answers: "E  Yes     K  No", closeMap: "M  Close",
        summary: "WASD move   J sword   K roll   Q potion   E talk   M map",
        all: [("WASD / Arrows", "Move"), ("J / Space", "Swing, or hold to spin"), ("K / Shift", "Roll, brief invulnerability"), ("Q", "Drink a potion"),
              ("E", "Talk, read, open"), ("M / Tab", "Map"), ("F / N", "Fullscreen / Mute"), ("V", "Pixel art / Low poly"), ("Esc", "Resume")])
    static let pad = KeyNames(
        begin: "Press A", go: "Press A", look: "RB", talk: "A", potion: "Y", drink: "Y", answers: "A  Yes     B  No", closeMap: "Back  Close",
        summary: "Stick move   X sword   B roll   Y potion   A talk   Back map",
        all: [("Stick / D-pad", "Move"), ("X", "Swing, or hold to spin"), ("B", "Roll, brief invulnerability"), ("Y", "Drink a potion"),
              ("A", "Talk, read, open"), ("Back", "Map"), ("RB", "Pixel art / Low poly"), ("Start", "Resume")])
    static let touch = KeyNames(
        begin: "Tap to begin", go: "Tap", look: "<>", talk: "", potion: "", drink: "Tap the flask", answers: "", closeMap: "Tap to close",
        summary: "Move with your left thumb, fight with your right",
        all: [("Left thumb", "Move"), ("Sword", "Swing, or hold to spin"), ("Arrows", "Roll, brief invulnerability"), ("Flask", "Drink a potion"),
              ("Bubble", "Talk, read, open"), ("Half circle", "Pixel art / Low poly"), ("Tap", "Resume")])

    /// '@' stands for the key to drink with in what people say.
    func fill(_ text: String) -> String {
        var out = ""
        for c in text { if c == "@" { out += drink } else { out.append(c) } }
        return out
    }
}
