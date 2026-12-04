/// Draws the same game as `PixelRenderer`, out of flat colored triangles and seen from an angle.
///
/// It works out what is where and which way light falls, and leaves the drawing itself to the graphics card, which the
/// platform talks to. For every frame shown, the platform calls `frame` and then does three things: it keeps what `takeUploads`
/// returns, sets `uniforms`, and goes through `draws` in order. After every step of the game, it calls `step`.
///
/// The world looks as deep as it is high: the view comes in at 45 degrees. That is also what the pixel art pretends, and what
/// the game works with when it decides whether a blow lands.
public final class LowPolyRenderer: GameReader {
    /// What has to be set up before drawing.
    public enum Pass: Int32 {
        /// Into the shadow map, seen from the sun.
        case shadow = 0
        /// What has a line around it, all but the ground, grass and water. It goes into a picture of its own, `edgeScale` times as large as the view, that holds
        /// how deep the line is (a little behind the thing itself) and how wide.
        case edges = 1
        case solid = 2
        /// As `solid`, without what has turned to glass.
        case cut = 3
        /// The lines, in one go over the whole view: black wherever something in the picture of `edges` is near enough.
        /// Comes after the water, which is blended but leaves no depth. From here on, everything is blended with what is there.
        case lines = 4
        /// How near the glass is, and nothing to see yet.
        case veil = 5
        /// The glass itself. From here on, nothing hides what comes later.
        case glass = 6
        /// Adds to what is there, or covers it thinly.
        case clear = 7
        /// The same, but in front of everything.
        case sign = 8

        /// Drawn with `Shaders.glassFragment`.
        public var mayBeGlass: Bool { self == .edges || self == .cut || self == .veil || self == .glass }
        public var leavesDepth: Bool { rawValue <= Pass.cut.rawValue || self == .veil }
        public var blends: Bool { rawValue >= Pass.lines.rawValue }
    }
    public struct Draw { public let pass: Pass, slot: Int, first: Int, count: Int }

    public let game: Game
    /// The same as those of the interface, for the sign with a key on it.
    var keys = KeyNames()
    public static let shadowSize = 2048

    public private(set) var uniforms = [Float](repeating: 0, count: Uniforms.count * 4)
    public private(set) var draws: [Draw] = []
    /// How many times as wide and high as the view the picture of `edges` is. With one depth for each pixel, lines would have steps
    /// that crawl along them while the camera moves.
    public private(set) var edgeScale = 1
    /// How large to draw the scene, which is then stretched over the view. A 4K screen has four times the pixels of a usual one, and all
    /// of them have to be lit and smoothed. At that size, few people see the difference.
    public private(set) var picture = (width: 0, height: 0)
    static let mostPixels = 2560 * 1440, fewerPixels = 1920 * 1080
    private var uploads: [(slot: Int, vertices: [Vertex])] = []

    let relief: Relief
    private let builder: GroundBuilder

    // MARK: State that only matters here

    /// Where the steps of the game left things, to blend between two of them.
    struct Walker { var from: Vec2, to: Vec2, fromZ: Float, toZ: Float, yaw: Float, fromYaw: Float, walk: Float, seen: Int }
    var walkers: [Int: Walker] = [:]
    var playerYaw: (from: Float, to: Float) = (0, 0)
    var lids: [Int: Float] = [:]
    private var mist: Float = 0.5
    /// How much of each land there is in the light. It changes slowly on the way from one to another.
    private var lands: SIMD4<Float>
    private var steps = 0

    // MARK: The frame being put together

    struct Lamp { var at: V3, radius: Float, color: RGB, strength: Float }
    var lamps: [Lamp] = []
    /// People and monsters.
    var figures = Mesh()
    /// What else moves and throws a shadow.
    var things = Mesh()
    /// Flames, sparks and smoke, which do not.
    var sparks = Mesh()
    /// Glows, trails and beams.
    var glows = Mesh()
    var signs = Mesh()
    var sky = Sky(clock: 0.5, ambient: RGB(1, 1, 1), gloom: 0)
    /// Between two steps of the game, 0 to 1, and the time that gives.
    var blend: Float = 1, now: Float = 0
    var focus = V3(0, 0, 0)
    private var ring = (at: Vec2.zero, radius: Float(0), width: Float(0), color: RGB(0, 0, 0))

    /// How steeply the view looks down, and how wide it is.
    static let pitch: Float = .pi / 4 + 0.03, lens: Float = 0.27
    static let right = V3(1, 0, 0), up = V3(0, cos(pitch), -sin(pitch)), back = V3(0, sin(pitch), cos(pitch))

    /// Meadow, autumn, fen and snow.
    private static let shadeByDay = [V3(0.075, 0.190, 0.300), V3(0.165, 0.095, 0.265), V3(0.045, 0.165, 0.190), V3(0.190, 0.260, 0.480)]
    private static let lightByDay = [V3(1.00, 0.930, 0.720), V3(1.00, 0.860, 0.600), V3(0.840, 0.930, 0.620), V3(1.00, 0.900, 0.860)]
    private static let shadeAtNight = [V3(0.030, 0.060, 0.150), V3(0.095, 0.035, 0.135), V3(0.015, 0.075, 0.095), V3(0.060, 0.085, 0.215)]
    private static let lightAtNight = [V3(0.300, 0.440, 0.700), V3(0.500, 0.330, 0.620), V3(0.230, 0.520, 0.500), V3(0.480, 0.600, 0.900)]

    public init(_ game: Game) {
        self.game = game
        relief = Relief(game.world)
        lands = .zero
        lands[game.world.biome(Tile(game.camera)).rawValue] = 1
        builder = GroundBuilder(world: game.world, relief: relief, painter: GroundPainter(seed: game.seed))
    }

    public func takeUploads() -> [(slot: Int, vertices: [Vertex])] { defer { uploads = [] }; return uploads }

    // MARK: - Steps

    /// After every step of the game.
    public func step() {
        steps += 1
        for e in enemies {
            let to = player.pos - e.pos
            guard var w = walkers[e.id] else {
                walkers[e.id] = Walker(from: e.pos, to: e.pos, fromZ: e.z, toZ: e.z, yaw: Self.yaw(to), fromYaw: Self.yaw(to), walk: 0, seen: steps)
                continue
            }
            w.from = w.to
            w.to = e.pos
            w.fromZ = w.toZ
            w.toZ = e.z
            w.fromYaw = w.yaw
            let gone = w.to - w.from
            w.walk += min(gone.length, 3) * 0.28
            // They face whoever they are after, and otherwise the way they go.
            let way: Vec2 = to.length < 165 || e.summoned || e.kind == .king ? to : gone
            if way.length > 0.05 { w.yaw += angleDelta(Self.yaw(way), w.yaw) * (e.kind == .golem ? 0.12 : 0.2) }
            w.seen = steps
            walkers[e.id] = w
        }
        openWindows()
        if steps % 64 == 0 { walkers = walkers.filter { $0.value.seen == steps } }
        playerYaw.from = playerYaw.to
        playerYaw.to += angleDelta(Self.yaw(player.roll > 0 ? player.rollDir : player.aim), playerYaw.to) * 0.35
        for (id, open) in lids where open < 1 { lids[id] = min(1, open + 0.06) }
        let here: Float = [0.42, 0.38, 1.15, 0.62][world.biome(Tile(camera)).rawValue]
        mist += (here - mist) * 0.01
        let land = world.biome(Tile(camera))
        var goal = SIMD4<Float>.zero
        goal[land.rawValue] = 1
        lands += (goal - lands) * 0.012
    }

    /// The turn that makes a figure look along `v`.
    static func yaw(_ v: Vec2) -> Float { atan2(v.x, v.y) }

    // MARK: - Frames

    /// Puts together what to show. `blend` runs from the last step but one (0) to the last (1). `zoom` is how many screen pixels
    /// a game pixel covers in the pixel art, so that both show about as much. `dim` darkens the world behind menus.
    /// `slow` is whether the last ones took too long.
    public func frame(blend: Float, width: Int, height: Int, zoom: Int, dim: Float, slow: Bool = false) {
        self.blend = blend
        now = Float(tick) - 1 + blend
        let at = previousCamera + (camera - previousCamera) * blend
        focus = V3(at.x, relief.height(at) * 0.8, at.y)
        sky = Sky(clock: clock, ambient: ambient, gloom: gloom)
        // Pixels of a large view are so small that nobody sees their steps, and four times as many would take too long.
        let full = Float(width) * Float(height), shrink = min(1, (Float(slow ? Self.fewerPixels : Self.mostPixels) / max(1, full)).squareRoot())
        picture = shrink < 1 ? (Int((Float(width) * shrink).rounded()), Int((Float(height) * shrink).rounded())) : (width, height)
        edgeScale = picture.width * picture.height <= 1_000_000 ? 2 : 1
        draws.removeAll(keepingCapacity: true)
        lamps.removeAll(keepingCapacity: true)
        ring.width = 0
        for m in [0, 1, 2, 3, 4] { clear(m) }
        things.outline = 1

        let aspect = Float(width) / Float(max(1, height)), tall = Float(height) / Float(max(1, zoom)) * 0.94
        let distance = tall / 2 / Self.lens
        let area = footprint(distance: distance, aspect: aspect)
        placeWindows()
        eyePlace = focus + Self.back * distance
        showLand(area)
        addFigures()
        addPickups()
        addProjectiles()
        addHazards()
        addParticles()
        addWeather(area)
        addEnding()
        addPrompt()
        setUniforms(distance: distance, aspect: aspect, area: area, dim: dim)
        finish()
    }

    private func clear(_ k: Int) {
        func wipe(_ m: inout Mesh) {
            let room = m.vertices
            m = Mesh()
            m.vertices = room
            m.vertices.removeAll(keepingCapacity: true)
        }
        switch k {
        case 0: wipe(&figures)
        case 1: wipe(&things)
        case 2: wipe(&sparks)
        case 3: wipe(&glows)
        default: wipe(&signs)
        }
    }

    struct Area { var west: Float, east: Float, north: Float, south: Float }

    /// The ground that is in view, as a box on the map.
    private func footprint(distance: Float, aspect: Float) -> Area {
        func ground(_ sx: Float, _ sy: Float) -> V3 {
            let a: V3 = Self.right * (sx * Self.lens * aspect), b: V3 = Self.up * (sy * Self.lens)
            let ray: V3 = a + b - Self.back
            let eye: V3 = Self.back * distance
            return focus + eye + ray * (eye.y / max(0.05, -ray.y))
        }
        let far = ground(1, 1), near = ground(1, -1), half = far.x - focus.x
        return Area(west: focus.x - half, east: focus.x + half, north: far.z, south: near.z)
    }

    private func setUniforms(distance: Float, aspect: Float, area: Area, dim: Float) {
        func set(_ k: Int, _ x: Float, _ y: Float, _ z: Float, _ w: Float = 0) {
            uniforms[k * 4] = x
            uniforms[k * 4 + 1] = y
            uniforms[k * 4 + 2] = z
            uniforms[k * 4 + 3] = w
        }
        // Columns of projection times view, for places relative to `focus`.
        let near: Float = distance * 0.25, far: Float = distance * 4, fy = 1 / Self.lens, fx = fy / aspect
        let p = (far + near) / (near - far), q = 2 * far * near / (near - far)
        let r = Self.right, u = Self.up, b = Self.back
        set(0, r.x * fx, u.x * fy, b.x * p, -b.x)
        set(1, r.y * fx, u.y * fy, b.y * p, -b.y)
        set(2, r.z * fx, u.z * fy, b.z * p, -b.z)
        set(3, 0, 0, -distance * p + q, distance)
        set(Uniforms.origin, focus.x, focus.y, focus.z, now)
        set(Uniforms.eye, b.x * distance, b.y * distance, b.z * distance, Float(edgeScale))
        set(Uniforms.ambient, ambient.r, ambient.g, ambient.b, sky.shadowStrength)
        set(Uniforms.sun, sky.shadow.x, sky.shadow.y, sky.clouds, sky.mist * mist)

        // It moves in whole texels, or edges would crawl along with the camera.
        let half = V3(ceilTo((area.east - area.west) / 2 + 24, 32), 0, ceilTo((area.south - area.north) / 2 + 24, 32))
        let tx = half.x * 2 / Float(Self.shadowSize), tz = half.z * 2 / Float(Self.shadowSize)
        let mx = ((area.west + area.east) / 2 / tx).rounded() * tx, mz = ((area.north + area.south) / 2 / tz).rounded() * tz
        set(Uniforms.shadowArea, mx, mz, half.x, half.z)

        for k in 0..<Uniforms.windowLimit { set(Uniforms.windows + k, windows[k].at.x, windows[k].at.y, windows[k].at.z, windows[k].radius) }
        let who = previousPlayerPos + (player.pos - previousPlayerPos) * blend
        set(Uniforms.player, playerVisible ? who.x : -9999, who.y, 0)
        set(Uniforms.glint, sky.glint.r, sky.glint.g, sky.glint.b)
        let day = clamp(ambient.r * 0.30 + ambient.g * 0.55 + ambient.b * 0.15, 0, 1)
        func hour(_ night: [V3], _ noon: [V3]) -> V3 {
            var sum = V3(0, 0, 0)
            for k in 0..<4 { sum += (night[k] + (noon[k] - night[k]) * day) * lands[k] }
            return sum
        }
        let shade = hour(Self.shadeAtNight, Self.shadeByDay), light = hour(Self.lightAtNight, Self.lightByDay)
        set(Uniforms.shade, shade.x, shade.y, shade.z, lerp(1, 0.35, day))
        set(Uniforms.light, light.x, light.y, light.z, lerp(0.55, 0.12, day))
        set(Uniforms.ring, ring.at.x, ring.at.y, ring.radius, ring.width)
        set(Uniforms.ringColor, ring.color.r, ring.color.g, ring.color.b)

        // The nearest ones count. Those at the edge of the list fade, so that none of them pops up.
        let middle = focus
        func gap(_ l: Lamp) -> Float { max(0, (l.at - middle).length - l.radius) }
        var shown = lamps.filter { $0.strength > 0.01 && gap($0) < distance * 1.3 }
        shown.sort { gap($0) < gap($1) }
        let limit = shown.count > Uniforms.lampLimit ? gap(shown[Uniforms.lampLimit]) : .infinity
        let count = min(shown.count, Uniforms.lampLimit)
        for k in 0..<count {
            let l = shown[k], s = l.strength * min(1, (limit - gap(l)) / 40)
            set(Uniforms.lamps + k * 2, l.at.x, l.at.y, l.at.z, l.radius)
            set(Uniforms.lamps + k * 2 + 1, l.color.r * s, l.color.g * s, l.color.b * s)
        }
        let f = filter(dim: dim)
        set(Uniforms.filter, f.x, f.y, f.z, Float(count))
    }

    private func ceilTo(_ v: Float, _ step: Float) -> Float { (v / step).rounded(.up) * step }

    /// Everything that moves goes into one heap, which is sent anew for every frame.
    private func finish() {
        var all = figures.vertices
        all.reserveCapacity(all.count + things.vertices.count + sparks.vertices.count + glows.vertices.count + signs.vertices.count)
        all += things.vertices
        let b = all.count
        all += sparks.vertices
        let c = all.count
        all += glows.vertices
        let d = all.count
        all += signs.vertices
        uploads.append((0, all))
        func draw(_ pass: Pass, _ from: Int, _ to: Int) { if to > from { draws.append(Draw(pass: pass, slot: 0, first: from, count: to - from)) } }
        let shady = sky.shadowStrength > 0.01
        if shady {
            for s in solids { draws.append(Draw(pass: .shadow, slot: s.slot, first: s.first, count: s.count)) }
            draw(.shadow, 0, b)
        }
        for s in solids where s.lined > 0 { draws.append(Draw(pass: .edges, slot: s.slot, first: s.first, count: s.lined)) }
        draw(.edges, 0, b)
        for s in solids where !s.glassy { draws.append(Draw(pass: .solid, slot: s.slot, first: s.first, count: s.count)) }
        draw(.solid, 0, c)
        for s in grasses { draws.append(Draw(pass: .solid, slot: s.slot, first: 0, count: s.count)) }
        for s in solids where s.glassy { draws.append(Draw(pass: .cut, slot: s.slot, first: s.first, count: s.count)) }
        for s in waters { draws.append(Draw(pass: .clear, slot: s.slot, first: 0, count: s.count)) }
        // One triangle that covers everything. It needs no corners of its own.
        draws.append(Draw(pass: .lines, slot: 0, first: 0, count: 3))
        for pass in [Pass.veil, .glass] { for s in solids where s.glassy { draws.append(Draw(pass: pass, slot: s.slot, first: s.first, count: s.count)) } }
        draw(.clear, c, d)
        draw(.sign, d, all.count)
    }

    func shine(_ at: V3, _ radius: Float, _ color: RGB, _ strength: Float) { lamps.append(Lamp(at: at, radius: radius, color: color, strength: strength)) }
    func halo(_ at: V3, _ radius: Float, _ color: RGB, _ strength: Float) {
        // In front of whatever it surrounds.
        glows.halo(at + Self.back * 5, radius, Paint(color), strength, right: Self.right, up: Self.up)
    }
    func roll(_ at: Vec2, radius: Float, width: Float, color: RGB, strength: Float) { ring = (at, radius, width, color * strength) }

    /// A place in the game, so many pixels above the ground there.
    func spot(_ p: Vec2, _ up: Float = 0) -> V3 { V3(p.x, relief.height(p) + up, p.y) }

    // MARK: - Windows

    /// The player and the king can be seen behind anything, through a window in it that opens and closes. Everybody else can be hidden,
    /// as in the pixel art.
    private var windows = [(at: V3, radius: Float)](repeating: (V3(0, 0, 0), 0), count: Uniforms.windowLimit)
    private var opening = [(from: Float, to: Float)](repeating: (0, 0), count: Uniforms.windowLimit)

    private func openWindows() {
        let falling = phase == .kingFalls && phaseTicks < Game.sunBursts
        let king = enemies.first { $0.kind == .king }.map { spot($0.pos, $0.z) } ?? (falling ? spot(fallenKing.pos, fallenHeight) : nil)
        let hidden = [playerVisible && (covered(spot(player.pos, 7)) || covered(spot(player.pos, 16))),
                      king.map { covered($0 + V3(0, 16, 0)) || covered($0 + V3(0, 34, 0)) } ?? false]
        for k in hidden.indices {
            let from = opening[k].to, to = from + ((hidden[k] ? 1 : 0) - from) * 0.16
            opening[k] = (from, to < 0.01 ? 0 : to)
        }
    }

    private func placeWindows() {
        func open(_ k: Int) -> Float { lerp(opening[k].from, opening[k].to, blend) }
        windows[0] = (spot(previousPlayerPos + (player.pos - previousPlayerPos) * blend, 10), 34 * open(0))
        if let king = enemies.first(where: { $0.kind == .king }), let w = walkers[king.id] {
            windows[1].at = spot(w.from + (w.to - w.from) * blend, lerp(w.fromZ, w.toZ, blend) + 24)
        } else if phase == .kingFalls { windows[1].at = spot(fallenKing.pos, fallenHeight + 24) }
        // Otherwise it closes where he was.
        windows[1].radius = 60 * open(1)
    }

    /// Whether anything in this part of the map may have a window in it. Things reach up into the view, so they can hide what is far behind them.
    private func windowed(_ x: Float, _ z: Float, _ w: Float, _ h: Float) -> Bool {
        windows.contains { $0.radius > 0 && $0.at.x + $0.radius + 40 > x && $0.at.x - $0.radius - 40 < x + w && $0.at.z + $0.radius + 90 > z && $0.at.z - $0.radius - 40 < z + h }
    }

    /// The same for a box, as `clear` in the shader has it, and a little more, since the wind moves things.
    private func windowed(_ low: V3, _ high: V3) -> Bool {
        let middle = (low + high) * 0.5, r = (high - low).length / 2 + 4
        return windows.contains { w in
            guard w.radius > 0 else { return false }
            let way = (eyePlace - w.at).unit, off = middle - w.at, nearer = off.dot(way)
            return nearer > -r && (off - way * nearer).length < w.radius + r
        }
    }
    private var eyePlace = V3(0, 0, 0)

    /// Whether something tall is between a place and the viewer.
    private func covered(_ p: V3) -> Bool {
        var far: Float = 4
        while far < 84 {
            let q = p + Self.back * far, t = Tile(Vec2(q.x, q.z))
            for y in (t.y - 1)...(t.y + 1) {
                for x in (t.x - 1)...(t.x + 1) {
                    if let id = world.prop(Tile(x, y)), fills(world.props[id], q) { return true }
                }
            }
            for s in world.shrines where q.y < 40 && fills(s, q) { return true }
            far += 3
        }
        return false
    }

    /// Roughly, and a little less than the drawing does.
    private func fills(_ p: Prop, _ q: V3) -> Bool {
        func within(_ r: Float, from low: Float, to high: Float) -> Bool {
            let f = foot(p), dx = q.x - f.x, dz = q.z - f.z
            return dx * dx + dz * dz < r * r && q.y > f.y + low && q.y < f.y + high
        }
        switch p.kind {
        case .tree: return within(12, from: 14, to: 44)
        case .house:
            let dx = q.x - Float(p.tile.x * 16 + 32), dz = q.z - Float(p.tile.y * 16 + 32)
            return abs(dx) < 31 && dz < 3 && dz > -33 && q.y < 48 - abs(dz + 15) * 1.2
        case .greatLantern: return within(9, from: 0, to: 58)
        case .pedestal: return within(10, from: 0, to: 17)
        case .ruin: return within(5, from: 0, to: 20)
        case .rock, .bush, .stump, .tallGrass, .flower, .litter, .reeds, .floating, .chest, .torch, .lamp, .ember, .clutter, .sign, .wall, .gate, .boulder: return false
        case .masonry: return within(8, from: 0, to: 12)
        }
    }

    private func fills(_ s: Shrine, _ q: V3) -> Bool {
        let off = Vec2(q.x, q.z) - s.center.center, r = off.length
        guard r < Shrine.wallOuter + 14, r > Shrine.wallInner - 14 else { return false }
        if q.y < 14 && r > Shrine.wallInner && r < Shrine.wallOuter && !Shrine.inGap(off, gate: s.gate) { return true }
        for (k, p) in ShrineArt.pillars(s.gate).enumerated() where (off - p).length < Float(ShrineArt.pillarRadius) && q.y < Float(ShrineArt.pillarHeight(k)) { return true }
        return false
    }

    // MARK: - Land

    /// One square of the map. Nothing in it changes, apart from the grass.
    private struct Chunk {
        var ground = (slot: 0, count: 0), grass = (slot: 0, count: 0), water = (slot: 0, count: 0)
        /// Props that can be cut, that move by themselves, and that give light.
        var cuttable: [Int] = [], lively: [Int] = [], standing = 0, used = 0
        /// How many corners of `ground` belong to props. They come first.
        var standingCorners = 0
        /// Which of them belong to each, and the box it is in.
        var parts: [(first: Int, count: Int, low: V3, high: V3)] = []
    }
    private var chunks: [Tile: Chunk] = [:]
    /// Shrines and then bridges, made when first seen.
    private var buildings: [Int: (slot: Int, count: Int)] = [:]
    /// The first `lined` corners have a line around them. Only what is `glassy` may turn to glass now, which takes three times as long.
    private var solids: [(slot: Int, first: Int, count: Int, lined: Int, glassy: Bool)] = [], grasses: [(slot: Int, count: Int)] = [], waters: [(slot: Int, count: Int)] = []
    private var nextSlot = 1, freeSlots: [Int] = [], frames = 0
    private static let kept = 72, chunkPixels = Float(GroundBuilder.chunk * tileSize)

    private func keep(_ m: Mesh, in old: Int = 0) -> (slot: Int, count: Int) {
        guard !m.vertices.isEmpty || old > 0 else { return (0, 0) }
        var slot = old
        if slot == 0 {
            if let free = freeSlots.popLast() { slot = free } else { slot = nextSlot; nextSlot += 1 }
        }
        uploads.append((slot, m.vertices))
        return (slot, m.vertices.count)
    }

    private func showLand(_ area: Area) {
        frames += 1
        solids.removeAll(keepingCapacity: true)
        grasses.removeAll(keepingCapacity: true)
        waters.removeAll(keepingCapacity: true)
        let s = Self.chunkPixels
        func index(_ v: Float) -> Int { Int((v / s).rounded(.down)) }
        // Trees reach up into the view from below it, and long shadows into it from all sides.
        let x0 = index(area.west - 60), x1 = index(area.east + 60), y0 = index(area.north - 20), y1 = index(area.south + 90)
        for y in (y0...y1).reversed() {
            for x in x0...x1 {
                let at = Tile(x, y)
                if chunks[at] == nil { chunks[at] = build(at) }
                show(at)
            }
        }
        // One more a frame on the side the view moves toward, so that no frame has to make several.
        let way = camera - previousCamera
        if abs(way.x) + abs(way.y) > 0.1 {
            let ahead: Float = 150, dx: Float = way.x > 0.05 ? ahead : way.x < -0.05 ? -ahead : 0, dy: Float = way.y > 0.05 ? ahead : way.y < -0.05 ? -ahead : 0
            search: for y in index(area.north - 20 + min(0, dy))...index(area.south + 90 + max(0, dy)) {
                for x in index(area.west - 60 + min(0, dx))...index(area.east + 60 + max(0, dx)) where chunks[Tile(x, y)] == nil {
                    chunks[Tile(x, y)] = build(Tile(x, y))
                    break search
                }
            }
        }
        for (k, sh) in world.shrines.enumerated() {
            let c = sh.center.center, r: Float = 130
            guard c.x + r > area.west, c.x - r < area.east, c.y + r > area.north - 20, c.y - r < area.south + 40 else { continue }
            if buildings[k] == nil {
                var m = Mesh()
                m.pose = m.pose.moved(c.x, 0, c.y)
                m.shrine(sh)
                buildings[k] = keep(m)
            }
            solids.append((buildings[k]!.slot, 0, buildings[k]!.count, buildings[k]!.count, windowed(c.x - r, c.y - r, r * 2, r * 2)))
            addShrine(k)
        }
        for (k, b) in world.bridges.enumerated() {
            let x = Float(b.tile.x * 16), z = Float(b.tile.y * 16), w = Float(b.columns * 16), h = Float(b.rows * 16)
            guard x + w > area.west - 20, x < area.east + 20, z + h > area.north - 20, z < area.south + 40 else { continue }
            let id = world.shrines.count + k
            if buildings[id] == nil {
                var m = Mesh()
                // Along x, or turned so that it runs south.
                m.pose = b.eastWest ? m.pose.moved(x, 0, z) : m.pose.moved(x + w, 0, z).turned(-.pi / 2)
                m.outline = 1
                m.bridge(b)
                buildings[id] = keep(m)
            }
            solids.append((buildings[id]!.slot, 0, buildings[id]!.count, buildings[id]!.count, false))
        }
        for (k, site) in world.charms.enumerated() {
            let c = site.tile.center
            guard c.x + 110 > area.west, c.x - 110 < area.east, c.y + 130 > area.north - 20, c.y - 40 < area.south + 40 else { continue }
            if let p = site.puzzle {
                let id = world.shrines.count + world.bridges.count + k
                if buildings[id] == nil {
                    var m = Mesh()
                    m.pose = m.pose.moved(Float(p.corner.x * 16), 0, Float(p.corner.y * 16))
                    m.ruinFloor(p)
                    buildings[id] = keep(m)
                }
                solids.append((buildings[id]!.slot, 0, buildings[id]!.count, 0, false))
            }
            addCharmSite(site)
        }
        forget()
    }

    private func show(_ at: Tile) {
        var c = chunks[at]!
        c.used = frames
        // Count what still stands. Cut grass means making the grass of this square again, which is quick.
        var standing = 0
        for id in c.cuttable where world.props[id].active { standing += 1 }
        if standing != c.standing {
            c.standing = standing
            c.grass = keep(grass(c.cuttable), in: c.grass.slot)
        }
        chunks[at] = c
        if c.ground.count > 0 {
            let s = Self.chunkPixels
            if windowed(Float(at.x) * s, Float(at.y) * s, s, s) {
                // Neighbors that are drawn the same way go together.
                var run = (first: 0, count: 0, glassy: false)
                func end() { if run.count > 0 { solids.append((c.ground.slot, run.first, run.count, run.count, run.glassy)) } }
                for p in c.parts {
                    let glassy = windowed(p.low, p.high)
                    if glassy != run.glassy {
                        end()
                        run = (p.first, 0, glassy)
                    }
                    run.count += p.count
                }
                end()
                solids.append((c.ground.slot, c.standingCorners, c.ground.count - c.standingCorners, 0, false))
            } else { solids.append((c.ground.slot, 0, c.ground.count, c.standingCorners, false)) }
        }
        if c.grass.count > 0 { grasses.append(c.grass) }
        if c.water.count > 0 { waters.append(c.water) }
        for id in c.lively { addLively(id) }
    }

    /// Those not seen for the longest time go first.
    private func forget() {
        while chunks.count > Self.kept {
            var oldest: (at: Tile, used: Int)?
            for (at, c) in chunks where c.used < oldest?.used ?? frames { oldest = (at, c.used) }
            guard let at = oldest?.at, let c = chunks.removeValue(forKey: at) else { return }
            for s in [c.ground.slot, c.grass.slot, c.water.slot] where s > 0 {
                // Nothing in it means it can be thrown away.
                uploads.append((s, []))
                freeSlots.append(s)
            }
        }
    }

    private func build(_ at: Tile) -> Chunk {
        var c = Chunk(), ground = Mesh(), water = Mesh()
        // The nearest first and the ground last, so that what is hidden in the end is not painted before.
        ground.glassy = true
        let n = GroundBuilder.chunk
        for y in ((at.y * n)..<((at.y + 1) * n)).reversed() {
            for x in (at.x * n)..<((at.x + 1) * n) {
                guard let id = world.prop(Tile(x, y)), world.props[id].tile == Tile(x, y) else { continue }
                let p = world.props[id]
                let first = ground.vertices.count
                stand(p, id, &ground, &c)
                guard ground.vertices.count > first else { continue }
                var low = V3(.infinity, .infinity, .infinity), high = V3(-.infinity, -.infinity, -.infinity)
                for v in ground.vertices[first...] {
                    low = pointwiseMin(low, V3(v.x, v.y, v.z))
                    high = pointwiseMax(high, V3(v.x, v.y, v.z))
                }
                c.parts.append((first, ground.vertices.count - first, low, high))
            }
        }
        ground.glassy = false
        c.standingCorners = ground.vertices.count
        builder.build(at.x, at.y, ground: &ground, water: &water)
        for id in c.cuttable where world.props[id].active { c.standing += 1 }
        c.ground = keep(ground)
        c.water = keep(water)
        c.grass = keep(grass(c.cuttable))
        return c
    }

    /// The foot of a prop.
    func foot(_ p: Prop) -> V3 { spot(Vec2(Float(p.tile.x * 16 + 8), Float(p.tile.y * 16 + 12))) }

    private func stand(_ p: Prop, _ id: Int, _ m: inout Mesh, _ c: inout Chunk) {
        let f = foot(p), plain = Pose()
        m.pose = plain.moved(f.x, f.y, f.z)
        defer { m.pose = plain }
        switch p.kind {
        case .tree: m.tree(p)
        case .rock: m.rock(p)
        case .bush: m.bush(p)
        case .stump: m.stump()
        case .tallGrass, .flower: c.cuttable.append(id)
        case .litter: m.litter(p)
        case .reeds: m.reeds(p)
        case .floating, .chest, .greatLantern, .pedestal, .torch, .lamp, .ember: c.lively.append(id)
        case .clutter: m.clutter(p)
        case .ruin: m.ruin(p)
        case .sign: m.signpost()
        case .masonry: m.masonry(p)
        // It may be somewhere else by now, so it is drawn with its ruin.
        case .boulder: break
        case .house:
            m.pose = plain.moved(Float(p.tile.x * 16 + 32), 0, Float(p.tile.y * 16 + 32))
            m.house(p.house)
            c.lively.append(id)
        case .wall, .gate: break
        }
        switch p.kind {
        case .lamp: m.lamp()
        case .torch: m.brazier()
        case .ember: m.glowing(p)
        case .pedestal: m.altar(p.biome)
        case .greatLantern: m.greatLantern()
        case .tree, .rock, .bush, .stump, .tallGrass, .flower, .litter, .reeds, .floating, .chest, .clutter, .ruin, .sign, .house, .wall, .gate, .masonry, .boulder: break
        }
    }

    private func grass(_ ids: [Int]) -> Mesh {
        var m = Mesh()
        for id in ids {
            let p = world.props[id], f = foot(p)
            // Off the tile grid by a few pixels, or fields would show rows.
            let dx: Float = p.kind == .tallGrass ? Float(p.look / 4 % 5 - 2) : 0, dz: Float = p.kind == .tallGrass ? Float(p.look / 512 % 5 - 5) : -4
            m.pose = Pose().moved(f.x + dx, f.y, f.z + dz)
            if p.kind == .flower { m.flower(p) } else if p.active { m.tallGrass(p) } else { m.stubble(p) }
        }
        return m
    }
}
