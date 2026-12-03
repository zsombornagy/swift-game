/// What a finger on the screen means where there are no buttons for it: on the title, in menus and in dialogue.
extension Interface {
    public enum Tap: Equatable { case press(Buttons), changeLook }

    /// `x` and `y` are in game pixels of the view.
    public func tap(_ x: Int, _ y: Int) -> Tap {
        switch phase {
        case .title:
            if looks.both, abs(y - top - 114) < 15, abs(x - seamAt(top + 110)) < 88 { return .changeLook }
            guard hasSave else { return .press(.confirm) }
            guard (top + 144..<top + 182).contains(y) else { return .press([]) }
            game.titleMenu.choice = y < top + 163 ? 0 : 1
            return .press(.confirm)
        case .dialogue:
            guard offers else { return .press(.interact) }
            for (box, button) in [(answers.yes, Buttons.interact), (answers.no, .roll)] where abs(x - box.x - box.w / 2) < box.w / 2 + 4 && abs(y - box.y - box.h / 2) < box.h / 2 + 8 {
                return .press(button)
            }
            for k in game.wardrobe.charms.indices where game.offersCharms {
                let r = wardrobeRow(k)
                if x >= r.x, x < r.x + r.w, y >= r.y, y < r.y + r.h { game.chooseCharm(k) }
            }
            return .press([])
        case .map, .paused, .dead, .victory: return .press(.confirm)
        case .playing, .kingFalls: return .press([])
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
