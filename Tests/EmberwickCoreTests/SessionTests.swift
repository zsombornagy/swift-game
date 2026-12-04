import XCTest
@testable import EmberwickCore

/// The same keys as `Bindings` has at first.
private let w: UInt8 = 26, s: UInt8 = 22, a: UInt8 = 4, d: UInt8 = 7, j: UInt8 = 13, k: UInt8 = 14, e: UInt8 = 8, q: UInt8 = 20, v: UInt8 = 25, f: UInt8 = 9

final class SessionTests: XCTestCase {
    /// A platform without a screen: it presses keys, and keeps files.
    private final class Desk {
        let session: Session
        var files: [[UInt8]]

        init(_ files: [[UInt8]] = [], cheats: Bool = false) {
            self.files = files + Session.files.dropFirst(files.count).map { _ in [] }
            var o = Session.Options(seed: 5)
            o.size = smallIsland
            o.cheats = cheats
            session = Session(o, files: files)
            session.abilities.quits = true
            session.abilities.hasKeyboard = true
            session.abilities.fillsScreen = true
            run(1)
        }
        func run(_ steps: Int) {
            for _ in 0..<steps { session.step() }
            while let (k, text) = session.takeFile() { files[k] = text }
        }
        func press(_ keys: UInt8...) {
            for k in keys {
                session.press(key: k)
                run(1)
                session.release(key: k)
                run(1)
            }
        }
        func press(pad b: PadButton) {
            session.update(pad: 0, buttons: 1 << UInt32(b.rawValue), stick: .zero)
            run(1)
            session.update(pad: 0, buttons: 0, stick: .zero)
            run(1)
        }
        /// Goes to the row with this name and takes it.
        func take(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
            guard find(label) else { return XCTFail("no \(label) among \(labels)", file: file, line: line) }
            press(Key.enter)
        }
        func find(_ label: String) -> Bool {
            for _ in labels where session.menus.last!.rows[session.menus.last!.choice].label != label { press(Key.down) }
            return labels.contains(label)
        }
        var labels: [String] { session.menus.last?.rows.map(\.label) ?? [] }
        var page: Menu.Page? { session.menus.last?.page }
        var phase: Phase { session.game.phase }
        /// Walks somewhere for a moment, so that this journey can be told from others.
        func walk(_ key: UInt8) {
            session.press(key: key)
            run(60)
            session.release(key: key)
            run(1)
        }
    }

    // MARK: - Journeys

    func testThreeJourneysCanBeKept() throws {
        let desk = Desk()
        XCTAssertEqual(desk.labels, ["New journey", "Options", "Quit"])
        desk.take("New journey")
        desk.take("Normal")
        XCTAssertEqual(desk.phase, .playing)
        XCTAssertNil(desk.page)
        XCTAssertNotNil(Journey(desk.files[0]), "a new journey is kept at once")
        desk.walk(d)
        desk.press(Key.escape)
        XCTAssertEqual(desk.page, .paused)
        XCTAssertEqual(desk.phase, .paused)
        desk.take("Main menu")
        XCTAssertEqual(desk.labels, ["Continue", "Journeys", "Options", "Quit"])
        XCTAssertEqual(desk.phase, .title)

        desk.take("Journeys")
        desk.take("2")
        desk.take("Normal")
        XCTAssertEqual(desk.phase, .playing)
        let first = try XCTUnwrap(Journey(desk.files[0])), second = try XCTUnwrap(Journey(desk.files[1]))
        XCTAssertNotEqual(first.seed, second.seed, "every journey has its own island")
        XCTAssertEqual(second.seed, desk.session.game.seed)

        // Next time, it goes on with the one that was played last, and the other is still there.
        desk.session.saveNow()
        desk.run(1)
        let next = Desk(desk.files)
        XCTAssertEqual(next.session.game.seed, second.seed)
        next.take("Continue")
        XCTAssertEqual(next.session.game.seed, second.seed)
        next.press(Key.escape)
        next.take("Main menu")
        let left = next.files[1]
        next.take("Journeys")
        next.take("1")
        next.take("Continue")
        XCTAssertEqual(next.session.game.seed, first.seed)
        XCTAssertEqual(next.session.game.player.pos.distance(to: try XCTUnwrap(Game(saved: desk.files[0])).player.pos), 0, accuracy: 0.01)
        XCTAssertEqual(next.files[1], left, "playing one leaves the others alone")
    }

    func testAJourneyCanBeHarder() throws {
        let desk = Desk(), seed = desk.session.game.seed
        desk.take("New journey")
        XCTAssertEqual(desk.page, .difficulty(0))
        XCTAssertEqual(desk.labels, ["Normal", "Hard", "Nightmare", "Back"])
        desk.press(Key.escape)
        XCTAssertEqual(desk.page, .title)
        XCTAssertEqual(desk.files[0], [], "looking does not begin anything")
        desk.take("New journey")
        desk.take("Nightmare")
        XCTAssertEqual(desk.phase, .playing)
        XCTAssertEqual(desk.session.game.difficulty, .nightmare)
        XCTAssertEqual(desk.session.game.seed, seed, "it is the island behind the title")
        XCTAssertEqual(try XCTUnwrap(Journey(desk.files[0])).difficulty, .nightmare)
        // It stays that way, and the next one can be different.
        let next = Desk(desk.files)
        next.take("Continue")
        XCTAssertEqual(next.session.game.difficulty, .nightmare)
        next.press(Key.escape)
        next.take("Main menu")
        next.take("Journeys")
        next.take("2")
        XCTAssertEqual(next.page, .difficulty(1))
        next.take("Hard")
        XCTAssertEqual(next.session.game.difficulty, .hard)
    }

    func testDeletingAsksFirst() {
        let desk = Desk()
        desk.take("New journey")
        desk.take("Normal")
        desk.press(Key.escape)
        desk.take("Main menu")
        let kept = desk.files
        desk.take("Journeys")
        desk.take("1")
        desk.take("Delete")
        XCTAssertEqual(desk.page, .erase(0))
        desk.press(Key.enter)
        XCTAssertEqual(desk.files, kept, "pressing on must not lose anything")
        XCTAssertEqual(desk.page, .journey(0))
        desk.take("Delete")
        desk.press(Key.escape)
        XCTAssertEqual(desk.files, kept)
        desk.take("Delete")
        desk.take("Delete it")
        XCTAssertEqual(desk.page, .journeys)
        XCTAssertEqual(desk.files[0], [], "nothing is left of it")
        desk.press(Key.escape)
        XCTAssertEqual(desk.labels, ["New journey", "Options", "Quit"])
        XCTAssertFalse(desk.session.game.hasSave, "nor behind the title")
        desk.take("New journey")
        desk.take("Normal")
        XCTAssertNotNil(Journey(desk.files[0]))
    }

    /// The only journey there was before there were slots, and the look, which had a file of its own.
    func testOldFilesStillCount() {
        let g = Game(seed: 9, size: smallIsland)
        g.begin()
        let desk = Desk([g.save(), [], [], [], Array("3d".utf8)])
        XCTAssertTrue(desk.session.settings.lowPoly)
        desk.take("Continue")
        XCTAssertEqual(desk.session.game.seed, 9)
        // Once there are settings, they count.
        desk.session.offerLooks()
        desk.press(v)
        XCTAssertFalse(Desk(desk.files).session.settings.lowPoly)
    }

    /// It may be from a later version, which can still read it.
    func testAJourneyThatCannotBeReadIsLeftAlone() {
        let strange = Array("emberwick-save 2\nseed 1\n".utf8)
        let desk = Desk([strange])
        XCTAssertEqual(desk.labels, ["Journeys", "Options", "Quit"])
        desk.take("Journeys")
        desk.take("1")
        XCTAssertEqual(desk.labels, ["Delete", "Back"])
        desk.press(Key.escape)
        desk.take("2")
        desk.take("Normal")
        XCTAssertEqual(desk.phase, .playing)
        XCTAssertEqual(desk.files[0], strange)
    }

    func testTheAutopilotKeepsNothing() {
        let g = Game(seed: 9, size: smallIsland)
        g.begin()
        var o = Session.Options(seed: 5)
        (o.size, o.demo) = (smallIsland, true)
        let session = Session(o, files: [g.save()])
        for _ in 0..<2000 { session.step() }
        XCTAssertEqual(session.game.phase == .title, false)
        XCTAssertEqual(session.game.seed, 5)
        session.saveNow()
        XCTAssertNil(session.takeFile())
    }

    // MARK: - The menu

    func testWhatClosesTheMenuDoesNotReachTheGame() {
        let desk = Desk()
        desk.press(Key.space)
        XCTAssertEqual(desk.page, .difficulty(0))
        // Space is also the sword.
        desk.session.press(key: Key.space)
        desk.run(30)
        XCTAssertEqual(desk.phase, .playing)
        XCTAssertEqual(desk.session.game.player.swing, 0)
        XCTAssertEqual(desk.session.game.player.charge, 0)
        desk.session.release(key: Key.space)
        desk.run(1)
        desk.session.press(key: Key.space)
        desk.run(1)
        XCTAssertGreaterThan(desk.session.game.player.swing + desk.session.game.player.charge, 0, "the next time it counts")
        desk.session.release(key: Key.space)

        // The same key opens and closes it, however long it is held.
        desk.session.press(key: Key.escape)
        desk.run(100)
        XCTAssertEqual(desk.phase, .paused)
        desk.session.release(key: Key.escape)
        desk.run(1)
        desk.session.press(key: Key.escape)
        desk.run(100)
        XCTAssertEqual(desk.phase, .playing)
    }

    func testAQuickHandIsUnderstoodOnASlowComputer() {
        let desk = Desk()
        for k in [Key.down, Key.enter] { desk.session.press(key: k); desk.session.release(key: k) }
        desk.run(1)
        XCTAssertEqual(desk.page, .options)
    }

    func testTheMenuWorksWithAnyDevice() {
        let desk = Desk()
        desk.press(pad: .a)
        desk.press(pad: .a)
        XCTAssertEqual(desk.phase, .playing)
        desk.press(pad: .start)
        XCTAssertEqual(desk.page, .paused)
        desk.press(pad: .down)
        desk.press(pad: .a)
        XCTAssertEqual(desk.page, .options)
        desk.session.update(pad: 0, buttons: 0, stick: Vec2(0, 0.9))
        desk.run(1)
        desk.session.update(pad: 0, buttons: 0, stick: .zero)
        XCTAssertEqual(desk.session.menus.last?.choice, 1)
        desk.press(pad: .b)
        desk.press(pad: .b)
        XCTAssertEqual(desk.phase, .playing)

        // A finger or the mouse finds every row of every page, and nothing beside it.
        desk.press(Key.escape)
        let i = desk.session.view.interface
        func middle(_ row: Int) -> (x: Int, y: Int)? {
            var found: [(Int, Int)] = []
            for y in 0..<i.viewHeight { for x in 0..<i.viewWidth where i.spot(x, y)?.row == row { found.append((x, y)) } }
            return found.isEmpty ? nil : found[found.count / 2]
        }
        XCTAssertNil(i.spot(2, 2))
        guard let p = middle(1) else { return XCTFail() }
        desk.session.point(x: p.x, y: p.y)
        XCTAssertEqual(desk.session.menus.last?.choice, 1)
        desk.session.tap(x: p.x, y: p.y)
        desk.run(1)
        XCTAssertEqual(desk.page, .options)
        for row in desk.session.menus.last!.rows.indices { XCTAssertNotNil(middle(row)) }
        guard let quiet = middle(0) else { return XCTFail() }
        desk.session.tap(x: i.left + 52 + 122 + 3 * 13 + 2, y: quiet.y)
        desk.run(1)
        XCTAssertEqual(desk.session.settings.music, 4)
        desk.take("Keyboard")
        for row in desk.session.menus.last!.rows.indices { XCTAssertNotNil(middle(row), "row \(row)") }
    }

    /// Everything fits on the smallest view, and a finger can hit it.
    func testThePagesFit() {
        let desk = Desk()
        desk.take("Options")
        desk.take("Keyboard")
        for page in [Menu.Page.journeys, .options, .keys(.keyboard), .keys(.pad)] {
            let i = desk.session.view.interface
            var menu = Menu(page: page)
            menu.rows = (0..<(page == .journeys ? 4 : page == .options ? 7 : page == .keys(.pad) ? 10 : 15)).map { .init(label: "Row \($0)", command: .back) }
            i.menu = menu
            for row in menu.rows.indices {
                let ys = (0..<i.viewHeight).filter { y in (0..<i.viewWidth).contains { i.spot($0, y)?.row == row } }
                XCTAssertGreaterThanOrEqual(ys.count, 11, "\(page) row \(row)")
                XCTAssertLessThan(ys.last ?? 999, 204, "\(page) row \(row)")
            }
        }
    }

    func testVolumesAreKeptAndHeard() {
        let desk = Desk()
        desk.take("Options")
        XCTAssertTrue(desk.find("Music"))
        desk.session.press(key: Key.left)
        desk.run(200)
        desk.session.release(key: Key.left)
        XCTAssertEqual(desk.session.settings.music, 0, "holding the key goes all the way")
        XCTAssertEqual(desk.session.settings.sound, 10)
        let next = Desk(desk.files).session
        XCTAssertEqual(next.settings.music, 0)

        func loudest(_ music: Float, _ sound: Float, _ s: Sound?) -> Float {
            var synth = Synth()
            (synth.musicGain, synth.soundGain) = (music, sound)
            synth.setMood(.battle)
            _ = synth.render(Synth.sampleRate)
            if let s { synth.trigger(s) } else { _ = synth.render(Synth.sampleRate) }
            return synth.render(Synth.sampleRate / 2).map(abs).max()!
        }
        XCTAssertLessThan(loudest(0, 1, nil), 0.005, "no music")
        XCTAssertGreaterThan(loudest(0, 1, .fanfare), 0.05, "but sounds")
        XCTAssertGreaterThan(loudest(1, 0, nil), 0.05)
        XCTAssertLessThan(loudest(0, 0, .fanfare), 0.005)
        XCTAssertLessThan(loudest(Settings.gain(5), 1, nil), loudest(1, 1, nil) * 0.6)
    }

    // MARK: - Keys and buttons

    func testKeysCanBeChanged() {
        let desk = Desk(), t: UInt8 = 23
        desk.take("Options")
        desk.take("Keyboard")
        desk.take("Sword")
        XCTAssertTrue(desk.session.menus.last!.listening)
        desk.press(t)
        XCTAssertFalse(desk.session.menus.last!.listening)
        XCTAssertEqual(desk.session.settings.bindings.codes(.attack, .keyboard), [t, Key.space, 27])
        // Whoever has the key already gets the other one.
        desk.take("Roll")
        desk.press(t)
        XCTAssertEqual(desk.session.settings.bindings.action(t, .keyboard), .roll)
        XCTAssertEqual(desk.session.settings.bindings.codes(.attack, .keyboard).first, k)
        // Escape leaves everything as it is.
        desk.take("Map")
        desk.press(Key.escape)
        XCTAssertEqual(desk.page, .keys(.keyboard))
        XCTAssertFalse(desk.session.menus.last!.listening)
        XCTAssertNotNil(desk.session.settings.bindings.codes(.map, .keyboard)[0])
        // Enter cannot be given away, nor can keys without a name.
        desk.take("Map")
        desk.press(Key.enter)
        XCTAssertTrue(desk.session.menus.last!.listening)
        desk.press(Key.escape)

        let next = Desk(desk.files)
        next.take("New journey")
        next.take("Normal")
        next.session.press(key: k)
        next.run(2)
        XCTAssertGreaterThan(next.session.game.player.swing + next.session.game.player.charge, 0)
        XCTAssertEqual(next.session.view.interface.keys.all[1].key, "K / Space", "the texts follow")
        XCTAssertEqual(next.session.view.interface.keys.all[2].key, "T / Shift")

        desk.take("Standard keys")
        XCTAssertEqual(desk.session.settings.bindings, Bindings())
    }

    func testButtonsCanBeChanged() {
        let desk = Desk()
        desk.take("Options")
        desk.take("Gamepad")
        XCTAssertTrue(desk.find("Sword"))
        desk.press(pad: .a)
        XCTAssertTrue(desk.session.menus.last!.listening)
        desk.press(pad: .up)
        XCTAssertTrue(desk.session.menus.last!.listening, "the cross always walks")
        desk.press(pad: .rightTrigger)
        XCTAssertFalse(desk.session.menus.last!.listening)
        XCTAssertEqual(desk.session.settings.bindings.codes(.attack, .pad), [PadButton.rightTrigger.rawValue, nil])
        XCTAssertEqual(Desk(desk.files).session.settings.bindings, desk.session.settings.bindings)
        desk.press(pad: .a)
        desk.press(pad: .start)
        XCTAssertFalse(desk.session.menus.last!.listening)
        XCTAssertEqual(desk.page, .keys(.pad), "Start only stopped it")
        XCTAssertEqual(desk.session.view.interface.keys.all[1].key, "RT")
    }

    /// However badly the keys are set, the menu can be opened and used.
    func testNobodyCanLockThemselvesOut() {
        var settings = Settings()
        var line = "emberwick-settings 1\n"
        for x in Action.allCases { line += "key \(x.name) - - -\n" }
        settings = Settings(text: Array(line.utf8))
        XCTAssertTrue(Action.allCases.allSatisfy { settings.bindings.codes($0, .keyboard) == [nil, nil, nil] })
        let desk = Desk([[], [], [], settings.text])
        desk.press(Key.enter)
        desk.press(Key.enter)
        XCTAssertEqual(desk.phase, .playing)
        desk.press(Key.escape)
        desk.take("Options")
        desk.take("Keyboard")
        desk.take("Standard keys")
        XCTAssertEqual(desk.session.settings.bindings, Bindings())
    }

    func testDamagedSettingsDoNoHarm() {
        XCTAssertEqual(Settings(text: []), Settings())
        XCTAssertEqual(Settings(text: Array("something else".utf8)), Settings())
        var changed = Settings()
        changed.music = 3
        changed.slot = 2
        changed.lowPoly = true
        changed.bindings.bind(23, to: .attack, column: 0, .keyboard)
        changed.bindings.bind(15, to: .drink, column: 1, .pad)
        XCTAssertEqual(Settings(text: changed.text), changed)
        var rng = RNG(seed: 12)
        for _ in 0..<2000 {
            var bad = changed.text
            for _ in 0..<4 { bad[rng.int(22..<bad.count)] = UInt8(rng.int(0..<256)) }
            let s = Settings(text: bad)
            XCTAssertTrue((0...10).contains(s.music) && (0...10).contains(s.sound) && (0..<Session.slotCount).contains(s.slot))
            for d in Bindings.Device.allCases {
                let codes = d.actions.flatMap { s.bindings.codes($0, d).compactMap { $0 } }
                XCTAssertEqual(codes.count, Set(codes).count, "a key does one thing")
                XCTAssertTrue(codes.allSatisfy { d.name(of: $0) != nil })
            }
        }
    }

    /// A Hungarian or German keyboard has Z where an American one has Y.
    func testKeysAreCalledWhatIsPrintedOnThem() {
        let desk = Desk()
        desk.session.label(key: e, 0xE9)  // é, which the font does not have
        desk.session.label(key: q, 97)
        desk.session.label(key: Key.space, 32)
        desk.run(1)
        XCTAssertEqual(desk.session.view.interface.keys.talk, "E")
        XCTAssertEqual(desk.session.view.interface.keys.drink, "A")
        XCTAssertTrue(desk.session.view.interface.keys.summary.hasPrefix("WASD move"))
    }

    func testOnlyThePlatformCanDoSomeThings() {
        let desk = Desk()
        desk.press(f)
        XCTAssertEqual(desk.session.takeRequest(), .fullscreen)
        desk.press(v)
        XCTAssertEqual(desk.session.takeRequest(), .look, "triangles cannot be drawn so far")
        desk.session.offerLowPoly()
        desk.press(v)
        XCTAssertNil(desk.session.takeRequest())
        XCTAssertFalse(desk.session.settings.lowPoly)
        desk.take("Quit")
        XCTAssertEqual(desk.session.takeRequest(), .quit)
    }

    func testCheatsEndAPause() {
        let desk = Desk(cheats: true)
        desk.press(31)
        XCTAssertEqual(desk.phase, .title, "there is no journey yet")
        desk.take("New journey")
        desk.take("Normal")
        desk.press(Key.escape)
        desk.press(31)
        XCTAssertEqual(desk.phase, .playing)
        XCTAssertNil(desk.page)
    }

    // MARK: - Several players

    /// The game has one player so far, but the devices do not mind how many there are.
    func testDevicesCanBeSharedOut() {
        var c = Controls()
        c.seats = [.init(keyboard: true, touch: false, pads: []), .init(keyboard: false, touch: false, pads: [7], uses: .pad)]
        c.press(key: d)
        c.update(pad: 7, buttons: 1 << UInt32(PadButton.x.rawValue), stick: Vec2(0, -1))
        c.update(pad: 8, buttons: 1 << UInt32(PadButton.b.rawValue), stick: .zero)
        let both = c.read()
        XCTAssertEqual(both[0].input, Input(move: Vec2(1, 0)))
        XCTAssertEqual(both[1].input, Input(move: Vec2(0, -1), held: .attack))
        XCTAssertEqual(c.seats.map(\.uses), [.keyboard, .pad], "each sees the names of their own buttons")

        // Alone, one has them all.
        c.seats = [.init()]
        XCTAssertEqual(c.read()[0].input, Input(move: Vec2(0, -1), held: [.attack, .roll]))
    }

    /// A press that is over before the next step still counts, once.
    func testShortPressesAreNotLost() {
        var c = Controls()
        c.press(key: j)
        c.release(key: j)
        c.update(pad: 1, buttons: 1 << UInt32(PadButton.b.rawValue), stick: .zero)
        c.update(pad: 1, buttons: 0, stick: .zero)
        XCTAssertEqual(c.read()[0].input.held, [.attack, .roll])
        XCTAssertEqual(c.read()[0].input.held, [])
        c.update(pad: 1, buttons: 0, stick: Vec2(.nan, 5))
        XCTAssertEqual(c.read()[0].input.move, .zero)
    }

    /// What one computer plays, another gets in four bytes.
    func testInputSurvivesBeingSent() {
        var c = Controls(), rng = RNG(seed: 4)
        for _ in 0..<500 {
            c.update(pad: 0, buttons: UInt32(rng.int(0..<2048)), stick: Vec2(rng.range(-1, 1), rng.range(-1, 1)))
            let i = c.read()[0].input
            XCTAssertEqual(Input(packed: i.packed), i)
        }
        for v in [Vec2(1, 0), Vec2(-1, -1), .zero] { XCTAssertEqual(Input(packed: Input(move: v).packed).move, v) }
        XCTAssertEqual(Input(packed: 0x80), Input(move: Vec2(-1, 0)), "nothing that can be sent goes too far")
    }

    /// The seed and every `Input` are the whole game: what was played here can be played again elsewhere, with the menu, the options and the
    /// drawing left out.
    func testAJourneyCanBePlayedAgainFromItsInput() {
        let desk = Desk()
        desk.take("New journey")
        desk.take("Normal")
        let twin = Game(seed: desk.session.game.seed, size: smallIsland)
        // As many steps on the title screen, which takes part in the clock.
        while twin.tick < desk.session.game.tick - desk.session.game.stats.ticks { twin.update(Input()) }
        twin.begin()
        while twin.tick < desk.session.game.tick { twin.update(Input()) }
        var rng = RNG(seed: 8), sent: [UInt32] = []
        let keys: [UInt8] = [w, a, s, d, j, k, e, Key.escape, Key.down, Key.left, v]
        for i in 0..<6000 {
            let key = keys[rng.int(0..<keys.count)]
            // Not to the title, where another journey would begin.
            if desk.session.menus.last?.page == .paused && desk.session.menus.last?.choice == 2 { desk.session.press(key: Key.escape) }
            else if rng.chance(0.5) { desk.session.press(key: key) } else { desk.session.release(key: key) }
            if i % 50 == 0 { for k in keys { desk.session.release(key: k) } }
            desk.session.step()
            sent.append(desk.session.lastInput.packed)
            guard desk.session.game.phase != .title else { return XCTFail("the journey was left at \(i)") }
        }
        for p in sent { twin.update(Input(packed: p)) }
        XCTAssertEqual(twin.player.pos, desk.session.game.player.pos)
        XCTAssertEqual(twin.save(), desk.session.game.save())
        XCTAssertGreaterThan(twin.stats.ticks, 1000)
    }

    // MARK: - The list at the lantern

    func testAFingerPicksACharm() {
        let desk = Desk()
        desk.take("New journey")
        desk.take("Normal")
        desk.session.touched()
        let g = desk.session.game, i = desk.session.view.interface
        g.player.charms = [.feather, .whirlwind, .glassHeart]
        g.askForCharm()
        while !i.offers { desk.run(1) }
        let last = g.wardrobe.charms.count - 1, r = i.wardrobeRow(last)
        desk.session.tap(x: r.x + 5, y: r.y + 5)
        desk.run(12)
        XCTAssertEqual(g.wardrobe.choice, last)
        XCTAssertEqual(g.phase, .dialogue)
    }
}
