/// The title, the pause screen and the pages of the menu: how they look, and what is where on them.
extension Interface {
    // MARK: - Where everything is

    private typealias Box = (x: Int, y: Int, w: Int, h: Int)

    /// A row, from edge to edge of what can be tapped.
    private func box(_ menu: Menu, _ k: Int) -> Box {
        switch menu.page {
        case .title: return (viewWidth / 2 - 70, top + 119 + k * 14, 140, 14)
        case .journeys, .difficulty:
            let slots = menu.rows.count - 1
            return k < slots ? (left + 52, top + 40 + k * 42, 280, 38) : (left + 122, top + 46 + slots * 42, 140, 16)
        case .journey, .erase: return (left + 122, top + 118 + k * 16, 140, 16)
        case .paused: return (left + 22, top + 88 + k * 18, 104, 18)
        case .options: return (left + 52, top + 56 + k * 18, 280, 18)
        case .keys: return (left + 34, top + 30 + k * 11 + (k >= menu.rows.count - 2 ? 4 : 0), 316, 11)
        }
    }

    /// Where the names of keys begin, and the steps of a volume.
    private static let keysFrom = 124, volumeFrom = 122, volumeStep = 13
    private func keyWidth(_ columns: Int) -> Int { (316 - Self.keysFrom) / columns }

    /// What is at this game pixel of the view.
    func spot(_ x: Int, _ y: Int) -> Menu.Spot? {
        guard let menu else { return nil }
        for (k, row) in menu.rows.enumerated() {
            let b = box(menu, k), dx = x - b.x
            guard dx >= 0, dx < b.w, y >= b.y, y < b.y + b.h else { continue }
            switch row.value {
            case .keys(let keys): return .init(row: k, part: dx < Self.keysFrom ? nil : min(keys.count - 1, (dx - Self.keysFrom) / keyWidth(keys.count)))
            // Left of the first step is silence.
            case .volume: return .init(row: k, part: dx < Self.volumeFrom - 20 ? nil : clamp((dx - Self.volumeFrom + Self.volumeStep) / Self.volumeStep, 0, 10))
            case .none, .text, .slot, .about: return .init(row: k)
            }
        }
        return nil
    }

    /// Between the names of the two looks, on the title screen.
    func onLooks(_ x: Int, _ y: Int) -> Bool { looks.both && abs(y - top - 106) < 11 && abs(x - seamAt(top + 102)) < 88 }

    // MARK: - The title and the pause screen

    func drawTitle() {
        // Other pages take its place.
        if let menu, menu.page != .title { return }
        ui.text("EMBERWICK", viewWidth / 2 + 2, top + 29, [Pal.index("r")], align: .center, scale: 5)
        ui.text("EMBERWICK", viewWidth / 2, top + 26, Pal.ramp("WYyyOOoR"), align: .center, scale: 5)
        ui.text("The nights are getting longer", viewWidth / 2, top + 70, Pal.ramp("S"), align: .center)
        drawLooks()
        ui.text(keys.summary, viewWidth / 2, top + 183, Pal.ramp("s"), align: .center)
        let journey = hasSave ? ", \(player.embers.count) of 3 embers, \(Self.time(stats.ticks))" : ""
        ui.text("Island \(seed)" + journey, viewWidth / 2, top + 193, Pal.ramp(hasSave ? "s" : "N"), align: .center)
        if savesItself {
            ui.text("Your journey saves itself. Close the \(place) whenever you like.", viewWidth / 2, top + 205, Pal.ramp("l"), align: .center)
        }
        let theme = Theme.current
        if !theme.name.isEmpty {
            ui.text(theme.name + (theme.author.isEmpty ? "" : " by " + theme.author), viewWidth / 2, top + 83, Pal.ramp("y"), align: .center)
        }
    }

    /// Their names on both sides of the seam, and between them the key that changes it.
    private func drawLooks() {
        guard looks.both else { return }
        let y = top + 102, x = seamAt(y), w = keyWidth(keys.look)
        key(&ui, keys.look, x - w / 2, y - 3)
        ui.text("Pixel art", x - w / 2 - 6, y, Pal.ramp(looks.lowPoly ? "s" : "YyO"), align: .right)
        ui.text("Low-poly 3D", x + w / 2 + 7, y, Pal.ramp(looks.lowPoly ? "YyO" : "s"))
    }

    /// What there is to close.
    private var place: String { isPage ? "page" : "game" }

    func drawPause() {
        dim(0.6)
        if let menu, menu.page != .paused { return }
        ui.text("Paused", viewWidth / 2, top + 28, Self.gold, align: .center, scale: 3)
        if savesItself {
            // Nobody wakes in the middle of a fight; see `Save.swift`.
            let fighting = activeShrine != nil || game.activeSite != nil || bossActive
            ui.text(fighting ? "Your journey is saved, but this fight would start over." : "Your journey is saved. You can close the \(place) and continue later.",
                    viewWidth / 2, top + 58, Pal.ramp("l"), align: .center)
        }
        // The keys are beside the menu, unless there are cheats to list.
        let middle = left + (cheats ? 190 : 222)
        if cheats {
            for (k, c) in (Cheat.allCases.dropFirst() + [.invincible]).enumerated() {
                ui.text("\(c.rawValue)", middle, top + 78 + k * 12, Pal.ramp("V"), align: .right)
                ui.text(c.label, middle + 12, top + 78 + k * 12)
            }
        } else {
            for (k, r) in keys.all.enumerated() {
                ui.text(r.key, middle, top + 84 + k * 13, Pal.ramp("y"), align: .right)
                ui.text(r.what, middle + 12, top + 84 + k * 13)
            }
        }
    }

    // MARK: - The menu

    func drawMenu() {
        guard let menu else { return }
        switch menu.page {
        case .title, .paused: break
        case .journeys: heading("Journeys")
        case .difficulty: heading("How hard will it be?")
        case .journey(let k), .erase(let k):
            heading("Journey \(k + 1)")
            if let slot = menu.about { draw(slot, String(k + 1), (left + 52, top + 40, 280, 38), false) }
            if case .erase = menu.page { ui.text("This gives up the journey for good.", viewWidth / 2, top + 96, Pal.ramp("P"), align: .center) }
        case .options:
            heading("Options")
        case .keys(let d):
            heading(d == .keyboard ? "Keyboard" : "Gamepad")
            let fixed = d == .keyboard ? "Esc always opens the menu" : "Start always opens the menu"
            ui.text(menu.listening ? d == .keyboard ? "Press the new key, or Esc to leave it as it is" : "Press the new button, or Start to leave it as it is" : fixed,
                    viewWidth / 2, top + 205, Pal.ramp(menu.listening ? "YyO" : "s"), align: .center)
        }
        for k in menu.rows.indices { draw(menu, k) }
    }

    private func heading(_ text: String) {
        dim(0.75)
        ui.text(text, viewWidth / 2, top + 8, Self.gold, align: .center, scale: 2)
    }

    private func draw(_ menu: Menu, _ k: Int) {
        let row = menu.rows[k], chosen = k == menu.choice, b = box(menu, k), color = Pal.ramp(chosen ? "YyO" : "S")
        let y = b.y + (b.h - 7) / 2
        switch row.value {
        case .none:
            let x: Int
            switch menu.page {
            case .paused, .options:
                x = b.x + 16
                ui.text(row.label, x, y, color)
            case .title, .journeys, .journey, .erase, .difficulty, .keys:
                x = b.x + b.w / 2 - Font.width(row.label) / 2
                ui.text(row.label, x, y, color)
            }
            if chosen { ui.blit(ItemArt.lantern, x - 13, y) }
        case .text(let value):
            ui.text(row.label, b.x + 16, y, color)
            ui.text("< " + value + " >", b.x + Self.volumeFrom, y, color)
            if chosen { ui.blit(ItemArt.lantern, b.x + 3, y) }
        case .volume(let v):
            ui.text(row.label, b.x + 16, y, color)
            if chosen { ui.blit(ItemArt.lantern, b.x + 3, y) }
            for i in 0..<10 {
                let x = b.x + Self.volumeFrom + i * Self.volumeStep
                ui.rect(x - 1, y - 2, 11, 11, Pal.ink)
                ui.rect(x, y - 1, 9, 9, Pal.index(i < v ? chosen ? "y" : "T" : "n"))
            }
            ui.text(v == 0 ? "Off" : "", b.x + Self.volumeFrom + 10 * Self.volumeStep + 4, y, Pal.ramp("s"))
        case .slot(let slot): draw(slot, row.label, b, chosen)
        case .about(let text):
            panel(b.x, b.y, b.w, b.h)
            if chosen { ui.rect(b.x + 3, b.y + 3, b.w - 6, b.h - 6, Pal.index("n")); ui.blit(ItemArt.lantern, b.x + 14, b.y + 14) }
            ui.text(row.label, b.x + 40, b.y + 9, color)
            ui.text(text, b.x + 40, b.y + 21, Pal.ramp("s"))
        case .keys(let names):
            if chosen { ui.rect(b.x, b.y, b.w, b.h, Pal.index("n")) }
            ui.text(row.label, b.x + 6, y, color)
            let w = keyWidth(names.count)
            for (c, name) in names.enumerated() {
                let x = b.x + Self.keysFrom + c * w, here = chosen && c == menu.column
                if here { ui.rect(x, b.y, w - 4, b.h, Pal.index(menu.listening ? "R" : "k")) }
                let none = c == 0 && row.lacks
                ui.text(here && menu.listening ? "..." : name ?? "-", x + 5, y, Pal.ramp(here ? "YyO" : none ? "P" : name == nil ? "N" : "S"))
            }
        }
    }

    private func draw(_ slot: Menu.Slot, _ number: String, _ b: Box, _ chosen: Bool) {
        panel(b.x, b.y, b.w, b.h)
        if chosen { ui.rect(b.x + 3, b.y + 3, b.w - 6, b.h - 6, Pal.index("n")) }
        ui.text(number, b.x + 14, b.y + 12, chosen ? Self.gold : Pal.ramp("s"), scale: 2)
        let x = b.x + 40, color = Pal.ramp(chosen ? "YyO" : "S")
        switch slot {
        case .empty: ui.text("A new journey", x, b.y + 15, color)
        case .unreadable: ui.text("This version cannot read this journey", x, b.y + 15, Pal.ramp("P"))
        case .journey(let j):
            ui.text("Island \(j.seed)", x, b.y + 9, color)
            ui.text(j.won ? "Dawn has returned" : "\(j.embers.count) of 3 embers", x, b.y + 21, Pal.ramp(j.won ? "y" : "s"))
            ui.text(Self.time(j.ticks), b.x + b.w - 12, b.y + 21, Pal.ramp("s"), align: .right)
            ui.text("\(j.hearts)", b.x + b.w - 12, b.y + 9, color, align: .right)
            ui.blit(ItemArt.heartFull, b.x + b.w - 14 - Font.width("\(j.hearts)") - 10, b.y + 8)
            let harder = j.difficulty != .normal
            if harder { ui.text(j.difficulty.label, b.x + 168, b.y + 23, Pal.ramp("O"), align: .center) }
            for (k, land) in [Biome.autumn, .fen, .snow].enumerated() {
                let has = j.embers.contains(land)
                ui.blit(has ? ItemArt.ember : ItemArt.emberEmpty, b.x + 150 + k * 14, b.y + (harder ? 6 : 12), remap: has ? ItemArt.emberTints[land] : nil)
            }
        }
    }
}
