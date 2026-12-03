/// What the texts call the keys, for whatever the player touched last.
struct KeyNames {
    let confirm: String, sword: String, roll: String, potion: String, talk: String, map: String, look: String
    /// Below the title.
    let summary: String
    /// For the pause screen.
    let all: [(key: String, what: String)]

    static let keyboard = KeyNames(
        confirm: "Enter", sword: "J", roll: "K", potion: "Q", talk: "E", map: "M", look: "V",
        summary: "WASD move   J sword   K roll   Q potion   E talk   M map",
        all: [("WASD / Arrows", "Move"), ("J / Space", "Swing sword"), ("K / Shift", "Roll, brief invulnerability"), ("Q", "Drink a potion"),
              ("E", "Talk, read, open"), ("M / Tab", "Map"), ("F / N", "Fullscreen / Mute"), ("V", "Pixel art / Low poly"), ("Esc", "Resume")])
    static let pad = KeyNames(
        confirm: "A", sword: "X", roll: "B", potion: "Y", talk: "A", map: "Back", look: "RB",
        summary: "Stick move   X sword   B roll   Y potion   A talk   Back map",
        all: [("Stick / D-pad", "Move"), ("X", "Swing sword"), ("B", "Roll, brief invulnerability"), ("Y", "Drink a potion"),
              ("A", "Talk, read, open"), ("Back", "Map"), ("RB", "Pixel art / Low poly"), ("Start", "Resume")])

    /// Stands for the key to drink with in what people say. Both names have one letter, so a text is as long as the game thinks.
    static let drink: Character = "@"
    func fill(_ text: String) -> String { String(text.map { $0 == Self.drink ? potion.first! : $0 }) }
}
