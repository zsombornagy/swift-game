/// What a finger on the screen means where there are no buttons for it: on the map and in dialogue.
extension Interface {
    /// `x` and `y` are in game pixels of the view.
    func tap(_ x: Int, _ y: Int) -> Buttons {
        switch phase {
        case .dialogue:
            guard offers else { return .interact }
            for (box, button) in [(answers.yes, Buttons.interact), (answers.no, .roll)] where abs(x - box.x - box.w / 2) < box.w / 2 + 4 && abs(y - box.y - box.h / 2) < box.h / 2 + 8 {
                return button
            }
            return []
        case .map, .dead, .victory: return .confirm
        // The menu has its own; see `spot`.
        case .title, .paused, .playing, .kingFalls: return []
        }
    }

    /// Which one is there in the list at the lantern.
    func charm(_ x: Int, _ y: Int) -> Int? {
        guard offers, game.offersCharms else { return nil }
        return game.wardrobe.charms.indices.first { k in
            let r = wardrobeRow(k)
            return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h
        }
    }

    /// Whether the player can walk and fight now, rather than read.
    public var acts: Bool { phase == .playing }
    public var hasPotion: Bool { player.potions > giftsInFlight }
    public var canUse: Bool { interactTarget != nil }

    /// Whether the dialogue waits for a yes or a no.
    var offers: Bool { dialogue.map { $0.offer != nil && $0.page == $0.pages.count - 1 && $0.shown >= $0.pages[$0.page].count } ?? false }

    /// Where a charm is in the list at the lantern.
    func wardrobeRow(_ k: Int) -> (x: Int, y: Int, w: Int, h: Int) {
        (viewWidth / 2 - 146, viewHeight - 88 - (game.wardrobe.charms.count - k) * 16, 130, 16)
    }

    /// Where the two answers are, above the text.
    var answers: (yes: (x: Int, y: Int, w: Int, h: Int), no: (x: Int, y: Int, w: Int, h: Int)) {
        let right = (viewWidth + 320) / 2, y = viewHeight - 68 - 25
        return ((right - 118, y, 52, 22), (right - 60, y, 52, 22))
    }
}
