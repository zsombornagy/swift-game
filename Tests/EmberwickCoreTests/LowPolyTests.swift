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
        // Less for strips that are seen from their edge.
        let outlined = moving[lines[0].first..<(lines[0].first + lines[0].count)]
        XCTAssertGreaterThan(outlined.filter { $0.extra >> 24 == 255 }.count * 2, outlined.count)
        XCTAssertTrue(moving[(lines[0].first + lines[0].count)...].allSatisfy { $0.extra >> 24 == 0 })
        XCTAssertEqual(r.draws.map(\.pass.rawValue), r.draws.map(\.pass.rawValue).sorted(), "passes come in order")
    }

    /// Browsers on Windows translate shaders to Direct3D, where this does not compile. Nothing else here would notice.
    func testShadowsAreReadInAWayThatDirect3DAllows() {
        for text in [Shaders.shadowVertex, Shaders.vertex] { XCTAssertFalse(text.contains("textureLod(shadowMap")) }
    }

    /// Two faces in the same plane flicker, since it is a matter of rounding which one is seen. This finds those that overlap, differ in
    /// color, and are not behind anything.
    private func flickering(_ m: Mesh) -> [String] {
        struct Face { var a: V3, b: V3, c: V3, n: V3, d: Float, color: UInt32, low: V3, high: V3 }
        func inside(_ p: V3, _ f: Face, _ margin: Float) -> Bool {
            for (from, to) in [(f.a, f.b), (f.b, f.c), (f.c, f.a)] {
                let side: V3 = f.n.cross(to - from).unit
                if side.dot(p - from) <= margin { return false }
            }
            return true
        }
        var faces: [Face] = []
        for k in stride(from: 0, to: m.vertices.count, by: 3) {
            let v = m.vertices[k..<(k + 3)].map { V3($0.x, $0.y, $0.z) }, cross = (v[1] - v[0]).cross(v[2] - v[0])
            let kind = m.vertices[k].extra >> 16 & 255
            guard cross.length > 0.02, kind == Material.solid.rawValue || kind == Material.figure.rawValue else { continue }
            let n = cross.unit
            faces.append(Face(a: v[0], b: v[1], c: v[2], n: n, d: n.dot(v[0]), color: m.vertices[k].color,
                              low: pointwiseMin(v[0], pointwiseMin(v[1], v[2])), high: pointwiseMax(v[0], pointwiseMax(v[1], v[2]))))
        }
        let back = LowPolyRenderer.back
        func hidden(_ p: V3) -> Bool {
            faces.contains { f in
                let slope = f.n.dot(back)
                guard abs(slope) > 0.001 else { return false }
                let t = (f.d - f.n.dot(p)) / slope
                return t > 0.06 && inside(p + back * t, f, 0)
            }
        }
        func differ(_ x: UInt32, _ y: UInt32) -> Bool {
            var sum = 0
            for shift: UInt32 in [0, 8, 16] {
                let a = Int(x >> shift & 255), b = Int(y >> shift & 255)
                sum += abs(a - b)
            }
            return sum > 40
        }
        var found: [String] = []
        for i in faces.indices {
            let f = faces[i]
            guard abs(f.n.dot(back)) > 0.05 else { continue }
            for j in (i + 1)..<max(i + 1, faces.count) {
                let g = faces[j]
                let apart = V3(repeating: 0.03)
                if any(f.low .> g.high + apart) || any(g.low .> f.high + apart) { continue }
                guard abs(f.n.dot(g.n)) > 0.9998, differ(f.color, g.color) else { continue }
                if [g.a, g.b, g.c].contains(where: { abs(f.n.dot($0) - f.d) > 0.03 }) { continue }
                search: for (one, other) in [(f, g), (g, f)] {
                    for u in 1..<12 {
                        for w in 1..<(12 - u) {
                            let s = Float(u) / 12, t = Float(w) / 12, p: V3 = one.a * (1 - s - t) + one.b * s + one.c * t
                            if inside(p, one, 0.04), inside(p, other, 0.04), !hidden(p) {
                                found.append("(\(Int(p.x * 10)), \(Int(p.y * 10)), \(Int(p.z * 10)))/10")
                                break search
                            }
                        }
                    }
                }
            }
        }
        return found
    }

    func testNothingFlickers() {
        func check(_ what: String, _ draw: (inout Mesh) -> Void) {
            var m = Mesh()
            draw(&m)
            let found = flickering(m)
            XCTAssertTrue(found.isEmpty, "\(what): \(found.count) at \(found.prefix(12).joined(separator: " "))")
        }
        for k in HouseKind.allCases { check("house \(k)") { $0.house(k) } }
        let w = Game(seed: 3, size: smallIsland).world
        for s in w.shrines { check("shrine \(s.biome)") { $0.shrine(s) } }
        for b in w.bridges.prefix(6) { check("bridge \(b.columns) x \(b.rows)") { $0.bridge(b) } }
        for b in Biome.allCases { check("altar \(b)") { $0.altar(b) } }
        check("lantern") { $0.greatLantern() }
        check("lamp") { $0.lamp() }
        check("brazier") { $0.brazier() }
        check("sign") { $0.signpost() }
        check("chest") { $0.chest(open: 0) }
        check("open chest") { $0.chest(open: 1) }
        for lit: Float in [0, 1] {
            check("boulder") { $0.boulder(lit: lit) }
            check("plate") { $0.plateSign(lit: lit) }
        }
        for site in w.charms { if let p = site.puzzle { check("floor of a ruin") { $0.ruinFloor(p) } } }
        var seen: [String: Int] = [:]
        for p in w.props {
            let name = "\(p.kind) \(p.biome)"
            guard [.clutter, .ruin, .masonry, .litter, .stump, .rock, .ember, .floating, .flower].contains(p.kind), seen[name, default: 0] < 12 else { continue }
            seen[name, default: 0] += 1
            check(name) { m in
                switch p.kind {
                case .clutter: m.clutter(p)
                case .ruin: m.ruin(p)
                case .masonry: m.masonry(p)
                case .litter: m.litter(p)
                case .stump: m.stump()
                case .rock: m.rock(p)
                case .ember: m.glowing(p)
                case .flower: m.flower(p)
                default: m.floating(p)
                }
            }
        }
        // Seen from all sides.
        for turn in 0..<6 {
            let pose = Pose().turned(Float(turn) * 1.05 + 0.2)
            for n in Game(seed: 3, size: smallIsland).npcs { check("\(n.name), turn \(turn)") { $0.pose = pose; $0.villager(n, look: 0, tick: 0, blink: false) } }
            for b in Biome.allCases { check("slime \(b), turn \(turn)") { $0.pose = pose; $0.slime(b, stretch: 1) } }
            check("big slime, turn \(turn)") { $0.pose = pose; $0.slime(.fen, stretch: 1, twins: true) }
            check("bat, turn \(turn)") { $0.pose = pose; $0.bat(flap: 0.4, dive: false) }
            check("husk, turn \(turn)") { $0.pose = pose; $0.husk(walk: 0.4, casting: 0.6) }
            check("golem, turn \(turn)") { $0.pose = pose; $0.golem(walk: 0.4, coiled: 0, dazed: false) }
            check("golem with raised fists, turn \(turn)") { $0.pose = pose; $0.golem(walk: 0.4, coiled: 0, dazed: false, raised: 1) }
            check("king, turn \(turn)") { $0.pose = pose; $0.king(tick: 10, rage: 0.3) }
            check("king with stolen fire, turn \(turn)") { $0.pose = pose; $0.king(tick: 10, rage: 0.3, power: .autumn) }
        }
    }

    /// The platforms read vertices by these offsets.
    func testVertexLayout() {
        XCTAssertEqual(MemoryLayout<Vertex>.stride, 32)
        XCTAssertEqual(Shaders.uniformCount * 4, LowPolyRenderer(Game(seed: 1, size: smallIsland)).uniforms.count)
    }
}
