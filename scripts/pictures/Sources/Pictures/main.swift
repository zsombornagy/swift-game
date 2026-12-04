import CSDL2
@testable import EmberwickCore

// Takes the pictures of docs/how-it-works.md out of the game itself. The same version always gives the same ones, apart from what
// graphics cards do differently in 3D. The only argument is the folder to put them in.

guard let folder = arguments().first else { failToStart("Where should the pictures go?") }
makeFolder(folder)

func keep(_ p: Picture, _ name: String) {
    guard write(encodeBMP(p.pixels, width: p.width, height: p.height), to: folder + "/" + name + ".bmp") else { failToStart("Cannot write \(name)") }
    print(name)
}

/// What a player would see now, in the smallest view.
func picture(_ view: PixelRenderer, interface: Bool = true) -> Picture {
    if !interface { view.layers.ui = view.layers.ui.map { _ in 0 } }
    return Picture(view.snapshot(), width: view.layers.width, height: view.layers.height)
}
func picture(_ g: Game, interface: Bool = true) -> Picture {
    let view = PixelRenderer(g)
    view.render()
    return picture(view, interface: interface)
}

/// Puts the player there, alone, at an hour from 0 to 1.
func visit(_ g: Game, _ p: Vec2, at hour: Float) {
    g.enter(.playing)
    g.dismissEnemies()
    g.player.pos = p
    g.arrive(in: g.world.biome(Tile(p)))
    g.snapCamera()
    g.timeOfDay = hour
    // Light changes slowly.
    for _ in 0..<400 { g.updateAmbient() }
    g.tick = 2000
    g.banner.age = 10_000
}

/// Late in the afternoon, when the lamps are lit and things still have a shadow.
let dusk: Float = 0.722

// MARK: - How a frame of pixel art comes about

func takeLight() {
    let g = Game(seed: 9)
    let place = g.world.village.center + Vec2(-75, 75)
    visit(g, place, at: dusk)
    let view = PixelRenderer(g)
    view.render()
    let finished = view.layers
    let clear = [SIMD4<Float>](repeating: SIMD4(0, 1, 0, 0), count: view.atmosphere.air.count)

    /// The same frame again, with only part of what makes it.
    func stage(_ c: Compositor, _ l: Lighting, air: [SIMD4<Float>], water: Bool) -> Picture {
        view.layers = finished
        c.resolve(view.canvas, lighting: l, air: air, depth: water ? view.painter.depth : [], mirror: water ? view.mirrorCanvas : nil, into: &view.layers.back)
        c.resolve(view.playerCanvas, lighting: l, air: air, into: &view.layers.player)
        c.resolvePlayerShadow(lighting: l, ground: view.canvas, into: &view.layers.player)
        c.resolve(view.frontCanvas, lighting: l, air: air, into: &view.layers.front)
        return picture(view, interface: false)
    }
    var plain = view.compositor, none = view.lighting, unlit = view.lighting
    plain.sky.ambient = RGB(1, 1, 1)
    none.begin(originX: view.layerOrigin.x, originY: view.layerOrigin.y)
    none.finish()
    // Taking every lamp away again leaves the shadows of the sun.
    for var lamp in view.lights {
        lamp.strength *= -1
        unlit.add(lamp, occluders: view.occluders)
    }
    unlit.finish()
    let stages = [stage(plain, none, air: clear, water: false), stage(view.compositor, unlit, air: clear, water: false),
                  stage(view.compositor, view.lighting, air: clear, water: false), stage(view.compositor, view.lighting, air: view.atmosphere.air, water: true)]
    keep(.sheet(stages.map { $0.enlarged(2) }, columns: 2), "light")

    // The four images that the graphics card gets, where nothing is shown as a checkerboard.
    view.layers = finished
    let l = finished, m = PixelRenderer.margin
    func layer(_ pixels: [UInt32], _ width: Int, _ offset: Int) -> Picture {
        var out = Picture([], width: l.width, height: l.height)
        for y in 0..<l.height {
            for x in 0..<l.width {
                let c = pixels[(y + offset) * width + x + offset], a = c >> 24, board: UInt32 = (x / 8 + y / 8) % 2 == 0 ? 0xE8 : 0xD4
                func mix(_ shift: UInt32) -> UInt32 { ((((c >> shift) & 255) * a + board * (255 - a)) / 255) << shift }
                out.pixels.append(0xFF00_0000 | mix(16) | mix(8) | mix(0))
            }
        }
        return out
    }
    keep(.sheet([layer(l.back, l.layerWidth, m), layer(l.player, l.layerWidth, m), layer(l.front, l.layerWidth, m), layer(l.ui, l.width, 0)].map { $0.enlarged(2) },
                columns: 2), "layers")

    keep(.sheet([0.29, 0.5, dusk, 0.95].map { hour in
        visit(g, place, at: hour)
        return picture(g, interface: false).enlarged(2)
    }, columns: 2), "day")
}

// MARK: - Fights, by the autopilot

/// Lets it play until `moment` has come for the `n`th time, with a little more health than it would have.
func fight(_ what: String, _ g: Game, hour: Float?, _ n: Int = 1, _ moment: (Game) -> Bool) -> Picture {
    var bot = Autopilot(), seen = 0, last = 0
    while g.tick < 60 * 60 * 5 {
        g.player.hp = max(g.player.hp, 7)
        if let hour { g.timeOfDay = hour }
        g.update(bot.input(for: g))
        _ = g.drainSounds()
        guard g.phase == .playing, g.banner.age > 160, g.player.hurtFlash == 0, g.tick - last > 25, moment(g) else { continue }
        last = g.tick
        seen += 1
        if seen == n { return picture(g).enlarged(2) }
    }
    failToStart("The fight for the picture of \(what) never came to that. Try another seed")
}

func takeFights() {
    func shrine(_ seed: UInt64, _ way: Cheat, sharp: Bool = true) -> Game {
        let g = Game(seed: seed, size: 112)
        g.enter(.playing)
        g.cheat(way)
        g.player.vessel = 12
        if sharp { g.player.damage = 2 }
        return g
    }
    let king = Game(seed: 7)
    king.enter(.playing)
    king.cheat(.boss)
    keep(.sheet([
        fight("embers", shrine(3, .cinderwood, sharp: false), hour: dusk, 6) { g in g.hazards.count { $0.kind == .embers && $0.hurts } >= 3 },
        fight("slimes", shrine(5, .mirefen), hour: dusk, 2) { g in
            g.enemies.contains { $0.big } && g.enemies.contains { $0.kind == .slime && !$0.big && $0.state == .acting && (31..<48).contains($0.age) }
        },
        fight("the ring of ice", shrine(4, .rimefell), hour: 0.85) { g in g.hazards.contains { $0.kind == .frost && (34..<70).contains($0.radius) } },
        fight("the king", king, hour: nil) { g in
            g.banner.age > 260 && g.enemies.contains { $0.kind == .king && $0.power == .snow } && g.hazards.contains { $0.kind == .frost && (55..<90).contains($0.radius) }
        },
    ], columns: 2), "fights")
}

// MARK: - The island, step by step

func draw(_ w: World) -> Picture {
    var out = Picture([], width: w.size, height: w.size)
    var monsters = Set<Int>()
    for s in w.spawns { monsters.insert(s.tile.y * w.size + s.tile.x) }
    w.ground.forEachTile { t in
        let land = w.biome[t].rawValue
        var c: UInt32 = switch w.ground[t] {
        case .water: 0x3A6EA5
        case .sand: 0xE8D090
        case .path: 0xF0C878
        case .plank: 0x7A4A28
        case .stone: 0x9A93A8
        default: [0x84B24E, 0xD8843A, 0x4E7A58, 0xE4EEF6][land]
        }
        switch w.prop(t).map({ w.props[$0].kind }) {
        case .tree, .bush: c = [0x3F7A3A, 0xA04A20, 0x28483C, 0x7FA0B4][land]
        case .rock: c = 0x77738A
        case .house: c = 0xC03A3A
        case .chest: c = 0xFFE040
        case .wall, .gate, .masonry: c = 0x4A4258
        case .greatLantern: c = 0xFFFFFF
        default: break
        }
        if monsters.contains(t.y * w.size + t.x) { c = 0xE02050 }
        out.pixels.append(0xFF00_0000 | c)
    }
    return out
}

func takeIsland() {
    let seed: UInt64 = 9, done = World(seed: seed, size: 112)
    var w = done
    (w.ground, w.biome) = (Grid(size: w.size, repeating: .water), Grid(size: w.size, repeating: .meadow))
    (w.sea, w.solid, w.propAt) = (Grid(size: w.size, repeating: false), Grid(size: w.size, repeating: false), Grid(size: w.size, repeating: -1))
    (w.props, w.spawns, w.shrines, w.huts, w.npcTiles, w.signText, w.bridges, w.charms) = ([], [], [], [], [], [:], [], [])
    // As in `WorldGenerator.run`.
    var g = WorldGenerator(world: w, plan: w.plan, noise: Noise(seed: seed), reserved: Grid(size: w.size, repeating: false))
    var steps: [Picture] = []
    g.shapeLand()
    g.clearGround()
    steps.append(draw(g.world))
    g.carvePaths()
    steps.append(draw(g.world))
    g.buildShrines()
    g.buildVillage()
    for land in Biome.allCases { g.hideHut(in: land) }
    steps.append(draw(g.world))
    g.growScenery()
    steps.append(draw(g.world))
    g.hideChests()
    g.placeMonsters()
    g.decorate()
    g.hideCharms()
    steps.append(draw(g.world))
    guard g.world.ground == done.ground, g.world.propAt == done.propAt else { failToStart("The steps of the island are not those of the game any more") }
    keep(.sheet(steps.map { $0.enlarged(3) }, columns: 5), "island")

    // How many steps it is to a shrine from everywhere, in bands.
    let far = done.distances(from: done.shrines[0].center), most = Float(far.cells.max() ?? 1)
    let colors = far.cells.map { d -> UInt32 in
        guard d >= 0 else { return 0xFF15_1020 }
        let t = Float(d) / most, band: Float = d / 5 % 2 == 0 ? 1 : 0.8
        func mix(_ a: Float, _ b: Float) -> UInt32 { UInt32(lerp(a, b, t) * band) }
        return 0xFF00_0000 | mix(255, 60) << 16 | mix(214, 60) << 8 | mix(90, 150)
    }
    keep(Picture(colors, width: far.size, height: far.size).enlarged(4), "bot")
}

// MARK: - The menu

func takeMenu() {
    func played(_ seed: UInt64, until: (Game) -> Bool) -> [UInt8] {
        let g = Game(seed: seed, size: 112)
        var bot = Autopilot()
        g.begin()
        while !until(g) && g.tick < 60 * 60 * 45 {
            g.update(bot.input(for: g))
            _ = g.drainSounds()
        }
        return g.save()
    }
    var options = Session.Options(seed: 7)
    options.size = 112
    let session = Session(options, files: [played(7) { $0.player.embers.count == 2 && $0.phase == .playing }, played(11) { $0.phase == .victory && $0.phaseTicks > 300 }])
    (session.abilities.quits, session.abilities.hasKeyboard, session.abilities.fillsScreen) = (true, true, true)
    func press(_ keys: UInt8...) {
        for k in keys {
            session.press(key: k)
            session.step()
            session.release(key: k)
            session.step()
        }
    }
    /// Goes to the row with this name and takes it.
    func take(_ label: String) {
        guard let rows = session.menus.last?.rows, rows.contains(where: { $0.label == label }) else { failToStart("The menu has no \(label) any more") }
        while let m = session.menus.last, m.rows[m.choice].label != label { press(Key.down) }
        press(Key.enter)
    }
    func page() -> Picture {
        for _ in 0..<30 { session.step() }
        session.view.render()
        return picture(session.view).enlarged(2)
    }
    session.step()
    take("Journeys")
    let journeys = page()
    press(Key.escape)
    take("Options")
    take("Keyboard")
    take("Sword")
    keep(.sheet([journeys, page()], columns: 2), "menu")
}

// MARK: - The four lands in 3D

@MainActor func takeLands() throws {
    let platform = try Platform(title: "Emberwick", hidden: true), g = Game(seed: 7), zoom = 2, w = Game.width * zoom, h = Game.height * zoom
    var out: [Picture] = []
    /// `steps` is how far to go on the way to a shrine, from the village or from where its land begins.
    for (toward, land, steps, hour) in [(Biome.snow, Biome.meadow, 22, Float(0.32)), (.autumn, .autumn, 24, 0.70), (.fen, .fen, 38, 0.93), (.snow, .snow, 20, 0.45)] {
        guard let goal = g.world.shrines.first(where: { $0.biome == toward })?.center else { continue }
        let far = g.world.distances(from: goal)
        var t = Tile(g.world.village.x, g.world.village.y + 2)
        func walk() { t = t.neighbors.filter { far[$0] >= 0 }.min { far[$0] < far[$1] } ?? t }
        while g.world.biome(t) != land && far[t] > 0 { walk() }
        for _ in 0..<steps { walk() }
        visit(g, t.center, at: hour)
        let view = PixelRenderer(g), world = LowPolyRenderer(g)
        // Until it has the light of this land.
        for _ in 0..<400 { world.step() }
        view.interface.looks.offer(lowPoly: true, .playing)
        platform.graphics.forgetScene()
        platform.graphics.refresh(view)
        world.frame(blend: 1, width: w, height: h, zoom: zoom, dim: 0)
        out.append(Picture(platform.graphics.capture(view, world, scale: zoom, width: Int32(w), height: Int32(h)), width: w, height: h))
    }
    keep(.sheet(out, columns: 2), "lands")
    platform.shutdown()
}

takeLight()
takeFights()
takeIsland()
takeMenu()
do { try takeLands() } catch { failToStart("There is no 3D here. \(error)") }
