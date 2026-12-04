import CSDL2
@testable import EmberwickCore

// Takes the pictures of docs/how-it-works.md and the recording in the README out of the game itself. The same version always gives the same ones, apart from what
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

/// A fight that always goes the same way, and a moment in it that is worth a picture.
struct Fight {
    let what: String
    /// The hour stays the same if there is one.
    let hour: Float?
    /// Which of the moments that fit.
    var number = 1
    let start: () -> Game
    let moment: (Game) -> Bool

    /// With a little more health than it would have.
    func step(_ g: Game, _ bot: inout Autopilot) {
        g.player.hp = max(g.player.hp, 7)
        if let hour { g.timeOfDay = hour }
        g.update(bot.input(for: g))
        _ = g.drainSounds()
    }

    /// Lets the bot play until then. Also says how many steps that took.
    func play() -> (game: Game, steps: Int) {
        let g = start()
        var bot = Autopilot(), seen = 0, last = 0, steps = 0
        while g.tick < 60 * 60 * 5 {
            step(g, &bot)
            steps += 1
            guard g.phase == .playing, g.banner.age > 160, g.player.hurtFlash == 0, g.tick - last > 25, moment(g) else { continue }
            last = g.tick
            seen += 1
            if seen == number { return (g, steps) }
        }
        failToStart("The fight for the picture of \(what) never came to that. Try another seed")
    }
}

func shrine(_ seed: UInt64, _ way: Cheat, sharp: Bool = true) -> Game {
    let g = Game(seed: seed, size: 112)
    g.enter(.playing)
    g.cheat(way)
    g.player.vessel = 12
    if sharp { g.player.damage = 2 }
    return g
}

let embers = Fight(what: "embers", hour: dusk, number: 6, start: { shrine(3, .cinderwood, sharp: false) }) { g in
    g.hazards.count { $0.kind == .embers && $0.hurts } >= 3
}
let slimes = Fight(what: "slimes", hour: dusk, number: 2, start: { shrine(5, .mirefen) }) { g in
    g.enemies.contains { $0.big } && g.enemies.contains { $0.kind == .slime && !$0.big && $0.state == .acting && (31..<48).contains($0.age) }
}
let ice = Fight(what: "the ring of ice", hour: 0.85, start: { shrine(4, .rimefell) }) { g in
    g.hazards.contains { $0.kind == .frost && (34..<70).contains($0.radius) }
}
let king = Fight(what: "the king", hour: nil, start: {
    let g = Game(seed: 7)
    g.enter(.playing)
    g.cheat(.boss)
    return g
}) { g in
    g.banner.age > 260 && g.enemies.contains { $0.kind == .king && $0.power == .snow } && g.hazards.contains { $0.kind == .frost && (55..<90).contains($0.radius) }
}

@MainActor func takeFights() {
    keep(.sheet([embers, slimes, ice, king].map { picture($0.play().game).enlarged(2) }, columns: 2), "fights")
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
}

// MARK: - How the bot finds its way

/// What it knows of the island at four moments, and where it has been.
func takeBot() {
    let g = Game(seed: 9, size: 112), island = draw(g.world), zoom = 4
    var bot = Autopilot(), trail: [Vec2] = [], shots: [Picture] = []
    let moments: [(Game) -> Bool] = [
        { g in g.player.pos.distance(to: g.world.village.center) > 12 * 16 }, { g in g.world.shrines.contains { g.found($0) } },
        { g in g.stats.shrines.count == 2 }, { g in g.phase == .victory },
    ]
    while shots.count < moments.count {
        guard g.tick < 60 * 60 * 30 else { failToStart("The bot did not finish the island in its picture") }
        g.update(bot.input(for: g))
        _ = g.drainSounds()
        trail.append(g.player.pos)
        guard moments[shots.count](g) else { continue }
        var known = island
        for k in known.pixels.indices where !g.explored.cells[k] { known.pixels[k] = 0xFF2A_2438 }
        var shot = known.enlarged(zoom)
        func dot(_ p: Vec2, _ size: Int, _ color: UInt32) {
            let x = Int(p.x) * zoom / tileSize - size / 2, y = Int(p.y) * zoom / tileSize - size / 2
            for dy in 0..<size { for dx in 0..<size where (0..<shot.width).contains(x + dx) && (0..<shot.height).contains(y + dy) { shot.pixels[(y + dy) * shot.width + x + dx] = color } }
        }
        for p in trail { dot(p, 2, 0xFF10_0818) }
        dot(g.player.pos, 12, 0xFF10_0818)
        dot(g.player.pos, 8, 0xFFFF_FFFF)
        shots.append(shot)
    }
    keep(.sheet(shots, columns: 4), "bot")
}

/// How the land gets its shape. The last one has to be what the game makes of it.
func takeLand() {
    let seed: UInt64 = 9, size = 112
    var empty = World(seed: seed, size: size)
    (empty.ground, empty.biome) = (Grid(size: size, repeating: .water), Grid(size: size, repeating: .meadow))
    (empty.sea, empty.propAt, empty.spawns) = (Grid(size: size, repeating: false), Grid(size: size, repeating: -1), [])
    let plan = empty.plan, noise = Noise(seed: seed), c = plan.center
    /// `shapeLand` on the smallest island, with only part of its noise.
    func shape(coast: Bool, borders: Bool, ponds: Bool) -> World {
        var w = empty
        for y in 0..<size {
            for x in 0..<size {
                let t = Tile(x, y), fx = Float(x), fy = Float(y), dx = fx - Float(c.x), dy = fy - Float(c.y), r = (dx * dx + dy * dy).squareRoot()
                let d = coast ? max(r + (noise.fbm(fx * 0.06, fy * 0.06) - 0.5) * 22 + 4, r - 2) : r + 4
                let a = atan2(dy, dx) + (borders ? (noise.fbm(fx * 0.08 + 50, fy * 0.08) - 0.5) * 1.1 : 0)
                var land = Biome.meadow
                // The meadow ends where the coast would, only further in.
                if (borders ? d - 4 : r) >= plan.meadow {
                    land = plan.shrines.min { abs(angleDelta(a, ($0.center.center - c.center).angle)) < abs(angleDelta(a, ($1.center.center - c.center).angle)) }!.biome
                }
                w.biome[t] = land
                if d > plan.shore {
                    w.ground[t] = d > plan.shore + 3 ? .water : land == .snow ? .snow : .sand
                } else {
                    w.ground[t] = ponds && noise.fbm(fx * 0.11 + 200, fy * 0.11 + 90) > (land == .fen ? 0.60 : 0.71) ? .water : land.ground
                }
            }
        }
        return w
    }
    let steps = [shape(coast: false, borders: false, ponds: false), shape(coast: true, borders: false, ponds: false),
                 shape(coast: true, borders: true, ponds: false), shape(coast: true, borders: true, ponds: true)]
    var g = WorldGenerator(world: empty, plan: plan, noise: noise, reserved: Grid(size: size, repeating: false))
    g.shapeLand()
    guard g.world.ground == steps[3].ground, g.world.biome == steps[3].biome else { failToStart("The land is not shaped as in the game any more") }
    keep(.sheet(steps.map { draw($0).enlarged(3) }, columns: 4), "land")
}

/// One island of the usual size beside some of the smallest, all to the same scale.
func takeSizes() {
    let large = draw(World(seed: 9)).enlarged(2), gap = 42
    let small = (1...8).map { draw(World(seed: UInt64($0), size: 112)).enlarged(2) }
    let beside = Picture.sheet(small, columns: 2, gap: gap), width = large.width + gap + beside.width
    var out = Picture([UInt32](repeating: 0xFF1A_1423, count: width * large.height), width: width, height: large.height)
    for (p, left) in [(large, 0), (beside, large.width + gap)] {
        for y in 0..<min(p.height, out.height) { for x in 0..<p.width { out.pixels[y * width + left + x] = p.pixels[y * p.width + x] } }
    }
    keep(out, "sizes")
}

/// The same place as tiles, with bent borders, painted, and as it is in the game.
func takeGround() {
    let g = Game(seed: 9), w = g.world
    /// The bridge with the most different ground around it.
    func variety(_ t: Tile) -> Int {
        var counts = [Int](repeating: 0, count: Ground.allCases.count)
        for dy in -6...6 { for dx in -11...11 { counts[Int(w.ground(Tile(t.x + dx, t.y + dy)).rawValue)] += 1 } }
        return counts.reduce(0) { $0 + min($1, 40) }
    }
    guard let bridge = w.bridges.map({ $0.at($0.length / 2, 1) }).max(by: { variety($0) < variety($1) }) else { failToStart("There is no bridge on this island") }
    visit(g, bridge.center, at: 0.5)
    let view = PixelRenderer(g)
    view.render()
    let width = view.layers.width, height = view.layers.height, left = view.layerOrigin.x + PixelRenderer.margin, top = view.layerOrigin.y + PixelRenderer.margin
    func flat(_ kind: Ground, _ t: Tile) -> UInt32 {
        switch kind {
        case .water: 0xFF3A_6EA5
        case .sand: 0xFFE8_D090
        case .meadow: 0xFF84_B24E
        case .autumn: 0xFFD8_843A
        case .fen: 0xFF4E_7A58
        case .snow: 0xFFE4_EEF6
        case .path: 0xFFC8_9860
        case .stone: 0xFF9A_93A8
        case .plank: 0xFF7A_4A28
        }
    }
    func panel(_ color: (Int, Int) -> UInt32) -> Picture {
        Picture((0..<height).flatMap { y in (0..<width).map { x in color(left + x, top + y) } }, width: width, height: height).enlarged(2)
    }
    var ground = Canvas(width: width, height: height)
    view.painter.draw(w, into: &ground, camX: left, camY: top)
    let tiles = panel { x, y in flat(w.ground(Tile(x >> 4, y >> 4)), Tile(x >> 4, y >> 4)) }
    let bent = panel { x, y in flat(view.painter.kind(w, x, y), Tile(x >> 4, y >> 4)) }
    let painted = panel { x, y in
        let c = ground.pixels[(y - top) * width + x - left]
        return c == Pal.water ? 0xFF3A_6EA5 : 0xFF00_0000 | Pal.baseRGB[Int(c & Pal.colorMask)]
    }
    keep(.sheet([tiles, bent, painted, picture(view, interface: false).enlarged(2)], columns: 2), "ground")
}

// MARK: - The menu

func takeMenu() {
    func played(_ seed: UInt64, _ d: Difficulty, until: (Game) -> Bool) -> [UInt8] {
        let g = Game(seed: seed, size: 112, difficulty: d)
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
    let session = Session(options, files: [played(7, .normal) { $0.player.embers.count == 2 && $0.phase == .playing }, played(11, .hard) { $0.phase == .victory && $0.phaseTicks > 300 }])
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
    take("3")
    let difficulty = page()
    press(Key.escape)
    take("2")
    take("Continue")
    press(Bindings().codes(.map, .keyboard)[0]!)
    let map = page()
    press(Key.escape, Key.escape)
    take("Main menu")
    take("Options")
    take("Keyboard")
    take("Sword")
    keep(.sheet([journeys, difficulty, page(), map], columns: 2), "menu")
}

// MARK: - The four lands in 3D

@MainActor func takeLands(_ platform: Platform) throws {
    let g = Game(seed: 7), zoom = 2, w = Game.width * zoom, h = Game.height * zoom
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
}

// MARK: - The recording at the top of the README

@MainActor func record(_ platform: Platform) throws {
    let zoom = 2, w = Game.width * zoom, h = Game.height * zoom, every = 4
    var film = Gif(width: w, height: h)
    /// From so many steps before the moment to so many after it. The look changes at a step counted from the moment, if at all.
    func scene(_ f: Fight, lowPoly: Bool, _ steps: ClosedRange<Int>, change: Int? = nil) throws {
        let moment = f.play().steps, g = f.start()
        let view = PixelRenderer(g), world = LowPolyRenderer(g)
        var bot = Autopilot(), shots: [Picture] = []
        view.interface.looks.offer(lowPoly: lowPoly, .playing)
        platform.graphics.forgetScene()
        for k in (1 - moment)...steps.upperBound {
            f.step(g, &bot)
            world.step()
            if k == change { view.interface.looks.change() }
            view.interface.looks.step(g.phase)
            guard k >= steps.lowerBound, (k - steps.lowerBound) % every == 0 else { continue }
            platform.graphics.refresh(view)
            world.frame(blend: 1, width: w, height: h, zoom: zoom, dim: 0)
            shots.append(Picture(platform.graphics.capture(view, world, scale: zoom, width: Int32(w), height: Int32(h)), width: w, height: h))
        }
        // Four steps are 6.7 hundredths of a second.
        film.add(shots, delay: 7)
        print("\(f.what): \(shots.count) pictures, \(film.finished.count / 1024) KB so far")
    }
    try scene(embers, lowPoly: false, -60...76, change: -8)
    try scene(slimes, lowPoly: true, -48...44)
    try scene(ice, lowPoly: false, -44...52)
    try scene(king, lowPoly: false, -60...60)
    guard write(film.finished, to: folder + "/gameplay.gif") else { failToStart("Cannot write the recording") }
}

takeLight()
takeFights()
takeIsland()
takeBot()
takeLand()
takeSizes()
takeGround()
takeMenu()
do {
    let platform = try Platform(title: "Emberwick", hidden: true)
    try takeLands(platform)
    try record(platform)
    platform.shutdown()
} catch { failToStart("There is no 3D here. \(error)") }
