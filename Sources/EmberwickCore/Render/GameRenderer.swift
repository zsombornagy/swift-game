/// Draws the current state of a `Game` as pixel art. Nothing here feeds back into
/// the simulation, so tests can skip rendering entirely.
public final class PixelRenderer: GameReader {
    public let game: Game
    /// How far the layers reach past the view on every side.
    public static let margin = 8

    // The world is drawn a little larger than the view, in three layers (behind
    // the player, the player, in front), so each can be shifted by a fraction
    // of a pixel when shown.
    public internal(set) var layers = Layers(width: Game.width, height: Game.height)
    /// What lies over the world. It is the same however the world is drawn.
    public let interface: Interface
    var keys: KeyNames { interface.keys }
    var canvas = Canvas(width: 0, height: 0)
    var playerCanvas = Canvas(width: 0, height: 0)
    var frontCanvas = Canvas(width: 0, height: 0)
    /// What the water reflects. Never shown by itself.
    var mirrorCanvas = Canvas(width: 0, height: 0)
    var lighting = Lighting(width: 0, height: 0)
    var atmosphere = Atmosphere(width: 0, height: 0)
    var compositor = Compositor()
    var sky = Sky(clock: 0.5, ambient: RGB(1, 1, 1), gloom: 0)
    var lights: [Light] = []
    var occluders: [Occluder] = []
    /// World pixel at the top left of the layers, and the pixel the player was drawn at.
    var layerOrigin = (x: 0, y: 0)
    var playerPixel = (x: 0, y: 0)
    var painter: GroundPainter
    /// Cut to shape when a shrine first comes into view.
    var shrineWalls: [Int: [ShrineArt.Strip]] = [:]

    public init(_ game: Game) {
        self.game = game
        interface = Interface(game)
        painter = GroundPainter(seed: game.seed)
        makeCanvases()
    }

    enum Drawable { case prop(Int), enemy(Int), npc(Int), pickup(Int), player, fallenKing, wall(Int, Int), thorn(Int, Int), briar(Int), chestThorn(Int, Int), beacon(Int, Int), rail(Int, Int) }

    public func render() {
        let cx = Int(camera.x.rounded(.down)) - viewWidth / 2 - PixelRenderer.margin
        let cy = Int(camera.y.rounded(.down)) - viewHeight / 2 - PixelRenderer.margin
        layerOrigin = (cx, cy)
        playerPixel = (Int(player.pos.x.rounded()), Int(player.pos.y.rounded()))

        sky = Sky(clock: clock, ambient: ambient, gloom: gloom)
        lighting.begin(originX: cx, originY: cy)
        atmosphere.update(world, sky: sky, tick: tick, originX: cx, originY: cy)
        lights.removeAll(keepingCapacity: true)
        occluders.removeAll(keepingCapacity: true)

        canvas.clear(Pal.water)
        playerCanvas.clear()
        frontCanvas.clear()
        mirrorCanvas.clear()
        painter.draw(world, into: &canvas, camX: cx, camY: cy)
        drawRuins(cx, cy)
        drawHazards(cx, cy)
        drawScene(cx, cy)
        // Everything from here on belongs to the front layer.
        swap(&canvas, &frontCanvas)
        // Trails lie behind whatever leaves them.
        drawParticles(cx, cy)
        drawProjectiles(cx, cy)
        drawSun(cx, cy)
        drawWeather(cx, cy)
        drawPrompt(cx, cy)
        swap(&canvas, &frontCanvas)

        interface.draw()

        for l in lights { lighting.add(l, occluders: occluders) }
        lighting.finish()
        compositor.sky = sky
        compositor.tick = tick
        compositor.water.begin(tick: tick, sky: sky)
        compositor.filter = filter(dim: interface.worldDim)
        compositor.resolve(canvas, lighting: lighting, air: atmosphere.air, depth: painter.depth, mirror: mirrorCanvas, into: &layers.back)
        compositor.resolve(playerCanvas, lighting: lighting, air: atmosphere.air, into: &layers.player)
        if playerVisible {
            compositor.resolvePlayerShadow(lighting: lighting, ground: canvas, into: &layers.player)
        }
        compositor.resolve(frontCanvas, lighting: lighting, air: atmosphere.air, into: &layers.front)
        interface.resolve(into: &layers.ui)
    }

    /// Only the hearts, texts and menus, for when the world is drawn by someone else.
    public func renderInterface() {
        interface.draw()
        interface.resolve(into: &layers.ui)
    }

    /// Draws whatever lies flat on the ground, gathers light and shadow, and
    /// returns everything that stands up, from back to front.
    private func collectScene(_ cx: Int, _ cy: Int) -> [Drawable] {
        var list = collectShrines(cx, cy) + collectBridges(cx, cy) + collectChestThorns(cx, cy)
        let x0 = cx / tileSize - 5, x1 = (cx + canvas.width) / tileSize + 2
        let y0 = cy / tileSize - 2, y1 = (cy + canvas.height) / tileSize + 4
        // Lamps and tall things far outside the view still throw light and shadow into it.
        let reach = 13
        for y in (y0 - 8)...(y1 + 8) {
            for x in (x0 - reach + 5)...(x1 + reach) {
                guard let id = world.prop(Tile(x, y)) else { continue }
                let p = world.props[id]
                guard p.tile == Tile(x, y) else { continue }
                emit(p, id, cx, cy)
                guard x >= x0, x <= x1, y >= y0, y <= y1 else { continue }
                switch p.kind {
                case .flower:
                    if p.biome == .autumn || p.biome == .fen {
                        // Every other one, or they would be everywhere.
                        let set = Scenery.mushrooms[p.biome]!, s = set[p.look / 2 % set.count]
                        guard p.look & 1 == 0 else { continue }
                        let left = x * 16 + 8 - s.width / 2 - cx, bottom = y * 16 + 15 - cy
                        lighting.contact(left + s.width / 2, bottom - 1, 6, 2)
                        canvas.blit(s, left, bottom - s.height, flip: p.look & 64 != 0)
                        continue
                    }
                    let s = Scenery.flowers[p.look % 12]
                    if p.biome != .snow || p.variant == 0 { canvas.blit(s, x * 16 - cx, y * 16 + 3 - cy, flip: p.look & 64 != 0) }
                case .litter:
                    let set = Scenery.litter[p.biome]!, s = set[p.look % set.count]
                    let left = x * 16 + 8 - s.width / 2 - cx + p.look / 8 % 5 - 2, bottom = y * 16 + 13 - cy
                    lighting.contact(left + s.width / 2, bottom - 1, s.width / 2, 2)
                    canvas.blit(s, left, bottom - s.height, flip: p.look & 64 != 0)
                case .floating: drawFloating(p, cx, cy)
                case .wall, .gate: break
                case .tallGrass where !p.active:
                    canvas.blit(Scenery.stubble[p.biome]!, x * 16 - 1 - cx, y * 16 + 6 - cy, flip: p.look & 64 != 0)
                default:
                    list.append((p.kind == .house ? Float(y + 2) * 16 : Float(y + 1) * 16 - 2, .prop(id)))
                }
            }
        }
        for i in enemies.indices {
            // The king floats above the rooftops; hiding behind one is unfair.
            list.append((enemies[i].pos.y + (enemies[i].kind == .king ? 64 : 0), .enemy(i)))
        }
        for i in hazards.indices where hazards[i].kind == .thorns { list.append((hazards[i].pos.y + 6, .briar(i))) }
        if phase == .kingFalls && phaseTicks < Game.sunBursts { list.append((fallenKing.pos.y + 64, .fallenKing)) }
        // After the fight, villagers come back with the light.
        if !bossActive { for i in npcs.indices where npcs[i].pos.distance(to: lanternPos) < dawnReach { list.append((npcs[i].pos.y, .npc(i))) } }
        for i in pickups.indices { list.append((pickups[i].pos.y, .pickup(i))) }
        if playerVisible { list.append((player.pos.y, .player)) }
        list.sort { $0.y < $1.y }
        return list.map { $0.what }
    }

    private func drawScene(_ cx: Int, _ cy: Int) {
        // Once the player is drawn, anything nearer goes on the front layer.
        var inFront = false
        for d in collectScene(cx, cy) {
            switch d {
            case .prop(let i): drawProp(i, cx, cy)
            case .enemy(let i): drawEnemy(enemies[i], cx, cy)
            case .npc(let i): drawNPC(npcs[i], cx, cy)
            case .pickup(let i): drawPickup(pickups[i], cx, cy)
            case .fallenKing: drawFallenKing(cx, cy)
            case .wall(let s, let k): drawWall(s, k, cx, cy)
            case .thorn(let s, let k): drawThorn(s, k, cx, cy)
            case .briar(let i): drawThorns(hazards[i], cx, cy)
            case .chestThorn(let k, let j): drawChestThorn(k, j, cx, cy)
            case .beacon(let s, let k): drawBeacon(s, k, cx, cy)
            case .rail(let b, let k): drawRail(b, k, cx, cy)
            case .player:
                swap(&canvas, &playerCanvas)
                drawPlayer(cx, cy)
                swap(&canvas, &playerCanvas)
                swap(&canvas, &frontCanvas)
                inFront = true
            }
        }
        if inFront { swap(&canvas, &frontCanvas) }
        if playerVisible {
            let breath = sin(Float(tick) * 0.03) * 1.5 + sin(Float(tick) * 0.23) * 0.5
            lights.append(Light(pos: player.pos + Vec2(0, -1), radius: player.lightRadius * 1.25 + breath, color: Light.lantern,
                                strength: 1.7, casts: ambient.g < 0.93))
        }
    }

    func nearWater(_ x: Int, _ y: Int) -> Bool {
        world.ground(Tile(x >> 4, (y + 6) >> 4)) == .water || world.ground(Tile(x >> 4, (y + 20) >> 4)) == .water
    }

    func mirror(_ s: Sprite, _ left: Int, _ base: Int, flip: Bool = false, remap: Remap? = nil, _ cx: Int, _ cy: Int) {
        guard base < canvas.height, base + s.height > 0, nearWater(left + s.width / 2 + cx, base + cy) else { return }
        mirrorCanvas.mirror(s, left, base, flip: flip, remap: remap, tick: tick, worldY: base + cy)
    }
}
