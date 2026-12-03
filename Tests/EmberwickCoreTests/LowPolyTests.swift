import XCTest
@testable import EmberwickCore

final class LowPolyTests: XCTestCase {
    /// What the graphics card would hold, by slot.
    private func take(_ r: LowPolyRenderer, _ slots: inout [Int: Int], _ check: ([Vertex]) -> Void = { _ in }) {
        for (slot, vertices) in r.takeUploads() {
            slots[slot] = vertices.isEmpty ? nil : vertices.count
            check(vertices)
        }
    }

    /// The same game has to come out whether or not anyone draws it, and however they do.
    func testDrawingDoesNotChangeTheGame() {
        let plain = Game(seed: 3, size: smallIsland), drawn = Game(seed: 3, size: smallIsland)
        var a = Autopilot(), b = Autopilot()
        let triangles = LowPolyRenderer(drawn), pixels = PixelRenderer(drawn)
        for i in 0..<6000 {
            plain.update(a.input(for: plain))
            drawn.update(b.input(for: drawn))
            triangles.step()
            if i % 10 == 0 {
                triangles.frame(blend: 0.5, width: 1152, height: 648, zoom: 3, dim: 1)
                _ = triangles.takeUploads()
            }
            // Changing to the other look now and then, as with the key.
            if i % 500 == 0 { pixels.render() }
            XCTAssertEqual(plain.player.pos, drawn.player.pos, "step \(i)")
            XCTAssertEqual(plain.enemies.map(\.pos), drawn.enemies.map(\.pos), "step \(i)")
            if plain.player.pos != drawn.player.pos { return }
        }
        XCTAssertEqual(plain.player.hp, drawn.player.hp)
        XCTAssertEqual(plain.rng.next(), drawn.rng.next(), "drawing used the game's random numbers")
    }

    /// Everything drawn was sent before, whole triangles only, and nothing is at a place that is not a number.
    func testDrawListIsSound() {
        let g = Game(seed: 5, size: smallIsland), r = LowPolyRenderer(g)
        var bot = Autopilot(), slots: [Int: Int] = [:], bad = 0, most = 0
        for i in 0..<9000 {
            g.update(bot.input(for: g))
            r.step()
            guard i % 15 == 0 else { continue }
            r.frame(blend: 1, width: 1920, height: 1080, zoom: 3, dim: 1)
            take(r, &slots) { vertices in
                for v in vertices where !(v.x.isFinite && v.y.isFinite && v.z.isFinite && v.nx.isFinite && v.ny.isFinite && v.nz.isFinite) { bad += 1 }
            }
            XCTAssertEqual(r.uniforms.filter { !$0.isFinite }.count, 0)
            XCTAssertTrue(r.draws.contains { $0.pass == .solid })
            for d in r.draws {
                XCTAssertEqual(d.count % 3, 0)
                XCTAssertLessThanOrEqual(d.first + d.count, slots[d.slot] ?? 0, "slot \(d.slot) at step \(i)")
            }
            most = max(most, slots.count)
        }
        XCTAssertEqual(bad, 0)
        XCTAssertLessThan(most, 300, "land that is far away should be forgotten")
    }

    /// All nine water colors of a theme reach the 3D water, each in its place.
    func testWaterFollowsTheTheme() {
        let names = Water.colors.map(\.name)
        let theme = Theme(Array(names.enumerated().map { "color \($0.element) 0000\($0.offset + 10)" }.joined(separator: "\n").utf8))
        XCTAssertEqual(theme.problems, [])
        let waters = GroundBuilder.Waters(theme)
        for (k, (land, sea)) in [(Biome.meadow, false), (.fen, false), (.snow, false)].enumerated() {
            for (i, t) in [Float(0), 0.5, 1].enumerated() {
                let b = Int(waters.color(land, sea: sea, deep: t).b.rounded())
                XCTAssertEqual(b, Int("\(k * 3 + i + 10)", radix: 16), names[k * 3 + i])
            }
        }
        XCTAssertEqual(waters.color(.fen, sea: true, deep: 0), waters.color(.meadow, sea: false, deep: 0), "the sea is clear everywhere")
    }

    /// The title screen shows both looks, and the game only the chosen one.
    func testTheTitleScreenShowsBothLooks() {
        let g = Game(seed: 3, size: smallIsland), view = PixelRenderer(g)
        func wait(_ steps: Int) { for _ in 0..<steps { g.update(Input()); view.interface.looks.step(g.phase) } }
        wait(30)
        XCTAssertFalse(view.interface.looks.shows.triangles, "nobody said that triangles can be drawn")
        view.interface.looks.change()
        XCTAssertFalse(view.interface.looks.lowPoly)

        view.interface.looks.offer(lowPoly: false, g.phase)
        view.render()
        let before = view.interface.seam
        XCTAssertTrue(view.interface.looks.shows == (true, true))
        XCTAssertTrue((0..<Game.width).contains(before.top) && (0..<Game.width).contains(before.bottom))
        view.interface.looks.change()
        wait(90)
        view.render()
        XCTAssertLessThan(view.interface.seam.top, before.top, "the chosen look has more room")
        XCTAssertTrue(view.interface.looks.shows == (true, true))

        g.begin()
        var steps = 0
        while view.interface.looks.shows.pixels && steps < 200 { wait(1); steps += 1 }
        XCTAssertLessThan(steps, 60, "the seam should be out of the way within a second")
        view.interface.looks.change()
        wait(10)
        XCTAssertTrue(view.interface.looks.shows == (true, true), "in the game the seam crosses the view")
        wait(50)
        XCTAssertTrue(view.interface.looks.shows == (true, false), "and is gone within a second")

        // Another journey in the same window looks the same.
        let next = PixelRenderer(Game(seed: 4, size: smallIsland))
        view.interface.looks.change()
        next.interface.carryOn(from: view.interface)
        XCTAssertTrue(next.interface.looks.lowPoly)
        next.interface.looks.onlyPixels()
        XCTAssertTrue(next.interface.looks.shows == (true, false))
    }

    /// A house in front of the player turns to glass around them, and is whole again once they leave.
    func testHousesShowWhoIsBehindThem() {
        let g = Game(seed: 3, size: smallIsland), r = LowPolyRenderer(g)
        g.begin()
        let house = g.world.props.first { $0.kind == .house }!, open = g.player.pos
        func window(at p: Vec2) -> Float {
            g.player.pos = p
            for _ in 0..<60 { r.step() }
            r.frame(blend: 1, width: 1152, height: 648, zoom: 3, dim: 0)
            let radius = r.uniforms[Uniforms.windows * 4 + 3]
            for pass in [LowPolyRenderer.Pass.cut, .veil, .glass] { XCTAssertEqual(r.draws.contains { $0.pass == pass }, radius > 0) }
            return radius
        }
        XCTAssertEqual(window(at: open), 0)
        XCTAssertGreaterThan(window(at: Vec2(Float(house.tile.x * 16 + 32), Float(house.tile.y * 16 - 8))), 30)
        XCTAssertEqual(window(at: Vec2(Float(house.tile.x * 16 + 32), Float(house.tile.y * 16 + 44))), 0, "in front of it")
    }

    /// Both looks name the buttons of a gamepad once it is used, and what people say stays as long as the game thinks.
    func testTextsNameWhatThePlayerUses() {
        let g = Game(seed: 3, size: smallIsland), view = PixelRenderer(g)
        func title() -> [UInt8] { view.render(); return view.interface.ui.pixels }
        let keyboard = title()
        g.controls = .pad
        XCTAssertNotEqual(title(), keyboard)
        g.controls = .keyboard
        XCTAssertEqual(title(), keyboard)

        g.begin()
        g.player.pos = g.npcs[0].pos + Vec2(0, 14)
        g.update(Input())
        let sign = view.prompt?.sign.pixels
        XCTAssertNotNil(sign)
        g.controls = .pad
        XCTAssertNotEqual(view.prompt?.sign.pixels, sign)
        for k in [KeyNames.keyboard, .pad, .touch] { XCTAssertEqual(k.fill("@ to drink"), k.drink + " to drink") }
    }

    /// Where there are no buttons, a finger goes by what is on the screen.
    func testTapsFindWhatIsThere() {
        let g = Game(seed: 3, size: smallIsland), view = PixelRenderer(g), i = view.interface
        g.controls = .touch
        i.looks.offer(lowPoly: false, g.phase)
        view.render()
        func tick(_ b: Buttons = []) { g.update(Input(held: b)); g.update(Input()) }
        for _ in 0..<30 { tick() }
        XCTAssertEqual(i.tap(i.seamAt(i.top + 110), i.top + 114), .changeLook)
        XCTAssertEqual(i.tap(10, 10), .press(.confirm))
        g.begin()
        XCTAssertEqual(i.tap(10, 10), .press([]), "there are buttons for this")

        g.say("Trader", ["A potion?"])
        g.dialogue?.offer = .potion
        XCTAssertEqual(i.tap(10, 10), .press(.interact), "it is still being written")
        while !i.offers { tick() }
        let yes = i.answers.yes, no = i.answers.no
        XCTAssertEqual(i.tap(yes.x + yes.w / 2, yes.y + yes.h / 2), .press(.interact))
        XCTAssertEqual(i.tap(no.x + no.w / 2, no.y + no.h / 2), .press(.roll))
        XCTAssertEqual(i.tap(10, 10), .press([]), "nobody buys by accident")

        // The second entry of the title menu, and then the first of the question it asks.
        let next = Game(saved: g.save())!, menu = PixelRenderer(next).interface
        for _ in 0..<30 { next.update(Input()) }
        menu.resize(width: Game.width, height: Game.height)
        guard case .press(let b) = menu.tap(Game.width / 2, menu.top + 170) else { return XCTFail() }
        next.update(Input(held: b))
        XCTAssertTrue(next.titleMenu.asking)
    }

    /// Only people and monsters have a line around them, drawn after they are and before anything that is see-through.
    func testFiguresHaveAnOutline() {
        let g = Game(seed: 3, size: smallIsland), r = LowPolyRenderer(g)
        g.begin()
        g.update(Input())
        r.step()
        r.frame(blend: 1, width: 1152, height: 648, zoom: 3, dim: 1)
        let moving = r.takeUploads().first { $0.slot == 0 }!.vertices, lines = r.draws.filter { $0.pass == .outline }
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].slot, 0)
        XCTAssertTrue(moving[lines[0].first..<(lines[0].first + lines[0].count)].allSatisfy { $0.extra >> 24 == 255 })
        XCTAssertTrue(moving[(lines[0].first + lines[0].count)...].allSatisfy { $0.extra >> 24 == 0 })
        XCTAssertEqual(r.draws.map(\.pass.rawValue), r.draws.map(\.pass.rawValue).sorted(), "passes come in order")
    }

    /// The platforms read vertices by these offsets.
    func testVertexLayout() {
        XCTAssertEqual(MemoryLayout<Vertex>.stride, 32)
        XCTAssertEqual(Shaders.uniformCount * 4, LowPolyRenderer(Game(seed: 1, size: smallIsland)).uniforms.count)
    }
}
