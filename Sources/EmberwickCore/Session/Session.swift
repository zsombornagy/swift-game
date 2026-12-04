/// Everything around a journey, the same on every platform: which one is played, the menu, the settings, the devices, and what
/// gets saved.
///
/// The platform hands in its files at the start and tells what happens to keys, gamepads and fingers. Sixty times a second it
/// calls `step`, and then shows `view` and `world`, keeps whatever `takeFile` returns, and does what `takeRequest` asks for.
///
/// `Game` is only the simulation. It knows nothing of this, and gets one `Input` for every step. So a second player, here or
/// elsewhere, means another seat in `Controls`, another `Input` for every step, and another view of the same game.
public final class Session {
    public struct Options: Sendable {
        /// Of the first new island. The others follow from it, unless all have to be this one.
        public var seed: UInt64
        public var sameSeed = false
        /// The width of new islands, or nil for the usual one.
        public var size: Int?
        /// The autopilot plays, and nothing is kept.
        public var demo = false
        public var cheats = false
        public init(seed: UInt64) { self.seed = seed }
    }

    /// What the platform can do, so that the menu only offers that.
    public struct Abilities: Sendable {
        public var quits = false, fillsScreen = false, hasKeyboard = false
        /// It runs in a page of a browser, which the texts then call that.
        public var isPage = false
        public init() {}
    }

    /// What only the platform can do. `look` means that triangles could not be drawn so far, and somebody wants to see them.
    public enum Request: Int32, Sendable { case look = 1, fullscreen, quit }

    public static let slotCount = 3
    /// The names of the files it keeps. The first is as old as saving itself, and the last is only read.
    public static let files = ["save.txt", "save-2.txt", "save-3.txt", "settings.txt", "look.txt"]
    private static let settingsFile = 3, oldLookFile = 4

    public private(set) var game: Game
    public private(set) var view: PixelRenderer
    /// Made when it is first wanted; see `openWorld`.
    public private(set) var world: LowPolyRenderer?
    /// How many screen pixels a game pixel covers.
    public private(set) var scale = 1
    public var abilities = Abilities() { didSet { namesAreStale = true } }
    public var synth = Synth()
    public private(set) var settings: Settings
    private let options: Options
    private var nextSeed: RNG
    private var autopilot = Autopilot()
    private var controls = Controls()
    private var repeater = Repeater()

    /// What is in the slots, also while nothing can be kept.
    private var slots: [[UInt8]]
    /// What the menu says about them. Reading a save takes too long to do it all the time.
    private var states: [Menu.Slot?]
    /// Where the journey on the screen belongs. Nil before a new one has begun.
    private var slot: Int?
    private var changedFiles: Set<Int> = []
    private var requests: [Request] = []
    private var keepsFiles = true

    /// The open pages, the one in front last. Empty while the game goes on.
    private(set) var menus: [Menu] = []
    /// What was tapped or clicked since the last step.
    private var taps: [(x: Int, y: Int)] = []
    /// The one in the list at the lantern that was tapped.
    private var wantedCharm: Int?
    /// What the menu wants to tell the game with the next step.
    private var owed: Buttons = []
    /// The last step of the simulation got this.
    private(set) var lastInput = Input()

    private var labels: [UInt8: String] = [:]
    private var namesAreStale = true
    private var namedFor = Controls.Kind.keyboard

    /// `files` is in the order of `Session.files`, and what is missing is empty.
    public init(_ options: Options, files: [[UInt8]] = [], uses: Controls.Kind = .keyboard) {
        func file(_ k: Int) -> [UInt8] { !options.demo && files.indices.contains(k) ? files[k] : [] }
        self.options = options
        nextSeed = RNG(seed: options.seed)
        settings = Settings(text: file(Self.settingsFile))
        if file(Self.settingsFile).isEmpty { settings.lowPoly = file(Self.oldLookFile) == Array("3d".utf8) }
        slots = (0..<Self.slotCount).map(file)
        states = slots.map { _ in nil }
        controls.bindings = settings.bindings
        controls.seats[0].uses = uses
        game = Game(seed: options.seed, size: options.size)
        view = PixelRenderer(game)
        setVolume()
        if let k = latest, let saved = Game(saved: slots[k]) {
            show(saved)
            slot = k
        }
        if !options.demo { open(.title) }
        updateNames()
    }

    // MARK: - Once for every step

    public func step() {
        let reading = controls.read()[0]
        lastInput = Input()
        if options.demo {
            lastInput = autopilot.input(for: game)
        } else if menus.isEmpty {
            lastInput = reading.input
            for t in taps { tapGame(t.x, t.y) }
            stepToCharm()
        } else {
            for t in taps { tapMenu(t.x, t.y) }
            let steps = repeater.next(reading.menu)
            if !menus.isEmpty { navigate(steps) }
            lastInput.held = owed
            owed = []
        }
        taps = []
        game.update(lastInput)
        // It keeps up even while it is not shown, so that it is in the right place when it is.
        world?.step()
        view.interface.looks.step(game.phase)
        followGame()
        save(ifDue: true)
        updateNames()
        fillMenu()
    }

    /// The game pauses by itself when that button is pressed, and a cheat may end it.
    private func followGame() {
        guard !options.demo else { return }
        switch game.phase {
        case .title: if menus.isEmpty { open(.title) }
        case .paused: if menus.isEmpty { open(.paused) }
        default: if !menus.isEmpty { closeMenu() }
        }
    }

    // MARK: - The journey

    /// The one that was played last, if it can be read, or else any.
    private var latest: Int? {
        let readable = slots.indices.filter { if case .journey = state($0) { true } else { false } }
        return readable.contains(settings.slot) ? settings.slot : readable.first
    }

    private func newGame(_ d: Difficulty = .normal) -> Game {
        Game(seed: options.sameSeed ? options.seed : UInt64(nextSeed.int(1..<1_000_000)), size: options.size, difficulty: d)
    }

    private func show(_ next: Game) {
        let old = view
        game = next
        view = PixelRenderer(next)
        view.interface.carryOn(from: old.interface)
        world = nil
        _ = view.fit(width: old.layers.width, height: old.layers.height)
        namesAreStale = true
    }

    /// Continues what is in this slot, or starts something new there, which is as hard as `d` says.
    func play(_ k: Int, _ d: Difficulty = .normal) {
        guard slots.indices.contains(k) else { return }
        if slots[k].isEmpty {
            // Unless it is the one behind the title already, and nobody has played it.
            if slot != nil || game.phase != .title { show(newGame(d)) } else if game.difficulty != d { show(Game(seed: game.seed, size: options.size, difficulty: d)) }
        } else if slot != k || game.phase != .title {
            guard let saved = Game(saved: slots[k]) else { return }
            show(saved)
        }
        slot = k
        change { $0.slot = k }
        closeMenu()
        game.begin()
    }

    /// Straight into a journey, without the menu.
    public func begin() { play(latest ?? slots.firstIndex { $0.isEmpty } ?? 0) }

    private func showTitle() {
        if let k = latest, let saved = Game(saved: slots[k]) {
            show(saved)
            slot = k
        } else {
            show(newGame())
            slot = nil
        }
    }

    private func erase(_ k: Int) {
        fill(k, [])
        if slot == k { showTitle() }
    }

    // MARK: - Files

    private func save(ifDue: Bool) {
        guard !options.demo, let slot else { return }
        let text = ifDue ? game.saveIfDue() ?? [] : game.save()
        guard !text.isEmpty else { return }
        fill(slot, text)
    }

    private func fill(_ k: Int, _ text: [UInt8]) {
        slots[k] = text
        states[k] = nil
        changedFiles.insert(k)
    }

    /// Saves in any case, such as when this may be the last that is heard of the player. `takeFile` has it then.
    public func saveNow() { save(ifDue: false) }

    /// What has to be kept, until there is nothing more. An empty text means that the file is not needed any more. `file` is its
    /// place in `Session.files`.
    public func takeFile() -> (file: Int, text: [UInt8])? {
        guard let k = changedFiles.min() else { return nil }
        changedFiles.remove(k)
        return (k, k == Self.settingsFile ? settings.text : slots[k])
    }

    /// Whether the last file could be kept. The game only promises it if so.
    public func kept(_ yes: Bool) {
        keepsFiles = yes
        view.interface.savesItself = yes && !options.demo
    }

    private func change(_ body: (inout Settings) -> Void) {
        let before = settings
        body(&settings)
        guard settings != before, !options.demo else { return }
        changedFiles.insert(Self.settingsFile)
    }

    // MARK: - The two looks

    /// Both can be drawn. `lowPoly` is the one to start with, and nil the one that was chosen last.
    public func offerLooks(lowPoly: Bool? = nil) {
        view.interface.looks.offer(lowPoly: lowPoly ?? settings.lowPoly, game.phase)
    }
    /// It works after all, and somebody asked for it.
    public func offerLowPoly() {
        offerLooks(lowPoly: true)
        change { $0.lowPoly = true }
    }

    private func changeLook() {
        guard view.interface.looks.both else { return requests.append(.look) }
        view.interface.looks.change()
        change { $0.lowPoly = view.interface.looks.lowPoly }
    }

    /// Gets the triangles ready. Returns whether they are new ones, and whatever was kept for the old ones can go.
    public func openWorld() -> Bool {
        guard world == nil else { return false }
        world = LowPolyRenderer(game)
        world?.keys = view.interface.keys
        return true
    }
    /// Whoever kept them has lost them.
    public func closeWorld() { world = nil }

    /// Fits the game to so many screen pixels. Afterwards, the size of the layers may have changed.
    public func fit(width: Int, height: Int) { scale = view.fit(width: width, height: height) }

    // MARK: - Sound

    private func setVolume() {
        synth.musicGain = Settings.gain(settings.music)
        synth.soundGain = Settings.gain(settings.sound)
    }

    /// Passes new sounds to the synthesizer. Call it even while nothing can be heard, so that they do not all play at once later.
    public func collectSounds(audible: Bool = true) {
        synth.setMood(game.mood)
        for s in game.drainSounds() where audible { synth.trigger(s) }
    }

    // MARK: - What happens to the devices

    /// Returns whether the game has a use for this key. If not, the platform may do with it what it likes.
    @discardableResult
    public func press(key k: UInt8) -> Bool {
        let listening = listens(to: .keyboard), new = controls.press(key: k)
        if listens(to: .pad) && k == Key.escape || listening {
            guard new else { return true }
            if k == Key.escape { stopListening() } else if Key.name(k) != nil { bind(k, .keyboard) }
            return true
        }
        let action = settings.bindings.action(k, .keyboard)
        if new { act(action) }
        if new, action == nil, options.cheats, Key.digits.contains(k), game.phase != .title, let c = Cheat(rawValue: Int(k - 29) % 10) { game.cheat(c) }
        return action != nil || [Key.enter, Key.keypadEnter, Key.escape].contains(k) || !menus.isEmpty && [Key.up, Key.down, Key.left, Key.right, Key.space, Key.backspace].contains(k)
    }
    public func release(key k: UInt8) { controls.release(key: k) }
    public func releaseKeys() { controls.releaseKeys() }

    /// What is printed on a key. Only plain letters and signs can be shown.
    public func label(key k: UInt8, _ c: UInt32) {
        // Those with a name of their own, such as the space bar, keep it.
        guard let name = Key.name(k), name.utf8.count == 1, c > 32, c < 127 else { return }
        let label = String(UnicodeScalar(UInt8(c >= 97 && c <= 122 ? c - 32 : c)))
        guard (labels[k] ?? name) != label else { return }
        labels[k] = label
        namesAreStale = true
    }

    /// How a gamepad is now; see `Controls`.
    public func update(pad id: Int, buttons: UInt32, stick: Vec2) {
        let listening = listens(to: .pad)
        for b in controls.update(pad: id, buttons: buttons, stick: stick) {
            if listening {
                guard listens(to: .pad) else { break }
                if b == PadButton.start.rawValue { stopListening() } else if PadButton.name(b) != nil { bind(b, .pad) }
            } else if b == PadButton.start.rawValue, listens(to: .keyboard) {
                stopListening()
            } else {
                act(settings.bindings.action(b, .pad))
            }
        }
    }
    public func remove(pad id: Int) { controls.remove(pad: id) }

    public func update(thumbs: Input) { controls.update(thumbs: thumbs) }
    /// A finger came down somewhere.
    public func touched() { controls.touched() }
    /// A button on the screen was tapped.
    public func tap(_ b: Buttons) { controls.tap(b) }
    /// The same for the button that changes the look.
    public func tapLook() { changeLook() }
    /// A finger or the mouse came down at this game pixel of the view, where there are no buttons.
    public func tap(x: Int, y: Int) { taps.append((x, y)) }
    /// The mouse moved.
    public func point(x: Int, y: Int) {
        guard !menus.isEmpty, !menus[menus.count - 1].listening, let spot = view.interface.spot(x, y) else { return }
        choose(spot.row)
        if case .keys = menus[menus.count - 1].rows[spot.row].value, let part = spot.part { menus[menus.count - 1].column = part }
    }
    public var uses: Controls.Kind { controls.seats[0].uses }
    /// A mouse click means something. While the player fights, it does not.
    public var takesClicks: Bool { !menus.isEmpty }
    /// Nobody wants to come back into the middle of a fight.
    public func pause() { if view.interface.acts { controls.tap(.pause) } }

    private func act(_ a: Action?) {
        switch a {
        case .look: changeLook()
        case .mute: synth.muted.toggle()
        case .fullscreen: requests.append(.fullscreen)
        default: break
        }
    }

    public func takeRequest() -> Request? { requests.isEmpty ? nil : requests.removeFirst() }

    private func tapGame(_ x: Int, _ y: Int) {
        if let k = view.interface.charm(x, y) { wantedCharm = k }
        lastInput.held.formUnion(view.interface.tap(x, y))
    }

    /// A finger picks from the list at once, but the game only knows up and down.
    private func stepToCharm() {
        guard let k = wantedCharm else { return }
        guard game.offersCharms, game.wardrobe.choice != k else { return wantedCharm = nil }
        lastInput.move = game.listWay == 0 ? Vec2(0, k > game.wardrobe.choice ? 1 : -1) : .zero
    }

    // MARK: - The menu

    private func open(_ page: Menu.Page) {
        menus.append(Menu(page: page))
        controls.ignoreHeld()
        fillMenu()
    }

    /// What was pressed in the menu must not also swing the sword.
    private func closeMenu() {
        menus = []
        repeater = Repeater()
        controls.ignoreHeld()
        fillMenu()
    }

    private func back() {
        switch menus.last?.page {
        case .title, nil: return
        case .paused: return resume()
        case .journeys, .journey, .erase, .difficulty, .options, .keys: menus.removeLast()
        }
        game.play(.blip)
    }

    private func resume() {
        owed = .pause
        closeMenu()
    }

    private func choose(_ row: Int) {
        let k = menus.count - 1
        guard menus[k].choice != row, menus[k].rows.indices.contains(row) else { return }
        menus[k].choice = row
        game.play(.blip)
    }

    private func navigate(_ steps: Directions) {
        guard let menu = menus.last, !menu.listening, menu.rows.indices.contains(menu.choice) else { return }
        if steps.contains(.back) { return back() }
        // Around the ends, because the way out is at the bottom.
        let n = menu.rows.count
        if steps.contains(.up) { choose((menu.choice + n - 1) % n) }
        if steps.contains(.down) { choose((menu.choice + 1) % n) }
        // On a slow computer, down and Enter may come in one step, and whoever pressed them means the new row.
        let way = (steps.contains(.right) ? 1 : 0) - (steps.contains(.left) ? 1 : 0), row = menu.rows[menus[menus.count - 1].choice]
        if way != 0 {
            switch row.value {
            case .volume(let v): setVolume(row.command, v + way)
            case .text: perform(row.command)
            case .keys(let keys):
                menus[menus.count - 1].column = clamp(menu.column + way, 0, keys.count - 1)
                game.play(.blip)
            case .none, .slot, .about: break
            }
        }
        if steps.contains(.accept) { perform(row.command) }
    }

    private func tapMenu(_ x: Int, _ y: Int) {
        guard let menu = menus.last else { return }
        if menu.listening { return stopListening() }
        if menu.page == .title, view.interface.onLooks(x, y) { return changeLook() }
        guard let spot = view.interface.spot(x, y) else { return }
        menus[menus.count - 1].choice = spot.row
        let row = menu.rows[spot.row]
        switch row.value {
        case .volume: if let part = spot.part { setVolume(row.command, part) }
        case .keys:
            guard let part = spot.part else { return }
            menus[menus.count - 1].column = part
            perform(row.command)
        case .none, .text, .slot, .about: perform(row.command)
        }
    }

    private func setVolume(_ what: Menu.Command, _ step: Int) {
        let v = clamp(step, 0, 10)
        change { if what == .music { $0.music = v } else { $0.sound = v } }
        // Whoever turns it up wants to hear something.
        synth.muted = false
        setVolume()
        game.play(.coin)
    }

    private func perform(_ c: Menu.Command) {
        switch c {
        case .open(let page):
            game.play(.blip)
            open(page)
        case .back: back()
        case .play(let k): play(k)
        case .start(let k, let d): play(k, d)
        case .erase(let k):
            erase(k)
            // Back to all of them, past the page about this one.
            menus.removeAll { $0.page == .erase(k) || $0.page == .journey(k) }
            game.play(.blip)
        case .resume: resume()
        case .leave:
            save(ifDue: false)
            showTitle()
            menus = []
            open(.title)
            game.play(.blip)
        case .quit: requests.append(.quit)
        case .music, .sound: break
        case .look: changeLook()
        case .fullscreen: requests.append(.fullscreen)
        case .bind:
            menus[menus.count - 1].listening = true
            controls.ignoreHeld()
            game.play(.blip)
        case .standardKeys:
            guard case .keys(let d)? = menus.last?.page else { return }
            changeBindings { $0.reset(d) }
            game.play(.confirm)
        }
    }

    private func listens(to d: Bindings.Device) -> Bool { menus.last.map { $0.listening && $0.page == .keys(d) } ?? false }

    private func stopListening() {
        menus[menus.count - 1].listening = false
        controls.ignoreHeld()
        game.play(.blip)
    }

    private func bind(_ code: UInt8, _ d: Bindings.Device) {
        guard let menu = menus.last, case .bind(let a) = menu.rows[menu.choice].command else { return }
        changeBindings { $0.bind(code, to: a, column: menu.column, d) }
        menus[menus.count - 1].listening = false
        controls.ignoreHeld()
        game.play(.confirm)
    }

    private func changeBindings(_ body: (inout Bindings) -> Void) {
        change { body(&$0.bindings) }
        controls.bindings = settings.bindings
        namesAreStale = true
    }

    private func updateNames() {
        guard namesAreStale || namedFor != uses else { return }
        (namesAreStale, namedFor) = (false, uses)
        let i = view.interface
        i.keys = KeyNames(uses, settings.bindings, labels: labels)
        world?.keys = i.keys
        i.isPage = abilities.isPage
        i.cheats = options.cheats
        i.savesItself = keepsFiles && !options.demo
        fillMenu()
    }

    // MARK: - What is on its pages

    private func state(_ k: Int) -> Menu.Slot {
        if let known = states[k] { return known }
        let s = slots[k].isEmpty ? Menu.Slot.empty : Journey(slots[k]).map { .journey($0) } ?? .unreadable
        states[k] = s
        return s
    }

    private func fillMenu() {
        if let k = menus.indices.last {
            menus[k].rows = rows(menus[k].page)
            switch menus[k].page {
            case .journey(let j), .erase(let j): menus[k].about = state(j)
            case .title, .journeys, .difficulty, .paused, .options, .keys: break
            }
            menus[k].choice = clamp(menus[k].choice, 0, menus[k].rows.count - 1)
        }
        view.interface.menu = menus.last
    }

    private func rows(_ page: Menu.Page) -> [Menu.Row] {
        let back = Menu.Row(label: "Back", command: .back)
        switch page {
        case .title:
            var out: [Menu.Row] = []
            if let k = latest { out.append(.init(label: "Continue", command: .play(k))) }
            if slots.allSatisfy({ $0.isEmpty }) {
                out.append(.init(label: "New journey", command: .open(.difficulty(0))))
            } else {
                out.append(.init(label: "Journeys", command: .open(.journeys)))
            }
            out.append(.init(label: "Options", command: .open(.options)))
            if abilities.quits { out.append(.init(label: "Quit", command: .quit)) }
            return out
        case .journeys:
            return slots.indices.map { k in
                let state = state(k)
                return Menu.Row(label: String(k + 1), value: .slot(state), command: .open(state == .empty ? .difficulty(k) : .journey(k)))
            } + [back]
        case .journey(let k):
            let go = state(k) == .unreadable ? [] : [Menu.Row(label: "Continue", command: .play(k))]
            return go + [.init(label: "Delete", command: .open(.erase(k))), back]
        case .difficulty(let k):
            return Difficulty.allCases.map { .init(label: $0.label, value: .about($0.about), command: .start(k, $0)) } + [back]
        case .erase(let k):
            // The first choice is always the harmless one.
            return [.init(label: "Keep it", command: .back), .init(label: "Delete it", command: .erase(k))]
        case .paused:
            return [.init(label: "Resume", command: .resume), .init(label: "Options", command: .open(.options)), .init(label: "Main menu", command: .leave)]
        case .options:
            var out = [Menu.Row(label: "Music", value: .volume(settings.music), command: .music),
                       Menu.Row(label: "Sound effects", value: .volume(settings.sound), command: .sound)]
            let looks = view.interface.looks
            if looks.both { out.append(.init(label: "Look", value: .text(looks.lowPoly ? "Low-poly 3D" : "Pixel art"), command: .look)) }
            if abilities.fillsScreen { out.append(.init(label: "Fullscreen", command: .fullscreen)) }
            if abilities.hasKeyboard && uses != .touch { out.append(.init(label: "Keyboard", command: .open(.keys(.keyboard)))) }
            if controls.hasPad || uses != .touch { out.append(.init(label: "Gamepad", command: .open(.keys(.pad)))) }
            return out + [back]
        case .keys(let d):
            return d.actions.map { a in
                let names = settings.bindings.codes(a, d).map { $0.map { KeyNames.name($0, d, labels) } }
                return Menu.Row(label: a.label, value: .keys(names), command: .bind(a), lacks: names.allSatisfy { $0 == nil } && d.usuallyHas(a))
            } + [.init(label: "Standard " + (d == .keyboard ? "keys" : "buttons"), command: .standardKeys), back]
        }
    }
}
