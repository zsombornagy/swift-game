import EmberwickCore

// The browser's counterpart to the SDL layer. JavaScript calls these functions
// and reads the results straight out of WebAssembly memory. The page has one
// thread, which is what makes the `nonisolated(unsafe)` state below safe.

/// One running game, plus buffers whose addresses never change.
private final class Session {
    nonisolated(unsafe) static var current = Session(Game(seed: 7), demo: false)

    let game: Game
    let view: PixelRenderer
    /// Made when it is first wanted.
    var world: LowPolyRenderer?
    var uploads: [(slot: Int, vertices: [Vertex])] = []
    var draws: [Int32] = []
    let demo: Bool
    var autopilot = Autopilot()
    var synth = Synth()

    static let maxSamples = 4096
    nonisolated(unsafe) static let samples = UnsafeMutablePointer<Float>.allocate(capacity: maxSamples)
    nonisolated(unsafe) static let offsets = UnsafeMutablePointer<Float>.allocate(capacity: 4)
    private static let maxLayer = (Game.maxWidth + 2 * PixelRenderer.margin) * (Game.maxHeight + 2 * PixelRenderer.margin)
    /// Back, player and front layers, then the interface, as RGBA bytes.
    nonisolated(unsafe) static let pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: maxLayer * 3 + Game.maxWidth * Game.maxHeight)

    init(_ game: Game, demo: Bool) {
        self.game = game
        view = PixelRenderer(game)
        game.showsQuitKey = false
        self.demo = demo
    }

    func export() {
        var out = Self.pixels
        for layer in [view.layers.back, view.layers.player, view.layers.front, view.layers.ui] {
            layer.withUnsafeBufferPointer { src in
                // Canvas wants red and blue the other way round from SDL.
                for i in 0..<src.count {
                    let c = src[i]
                    out[i] = (c & 0xFF00_FF00) | (c >> 16 & 0xFF) | (c & 0xFF) << 16
                }
            }
            out += layer.count
        }
    }
}

/// `size` is the width of the map in tiles, or 0 for the usual one.
@_expose(wasm, "start") @_cdecl("start")
func start(seed: UInt32, size: Int32, demo: Int32) {
    let old = Session.current.view.interface
    Session.current = Session(Game(seed: UInt64(seed), size: size > 0 ? Int(size) : nil), demo: demo != 0)
    Session.current.view.interface.carryOn(from: old)
}

/// Advances one sixtieth of a second. `held` uses the raw values of `Buttons`.
@_expose(wasm, "step") @_cdecl("step")
func step(moveX: Float, moveY: Float, held: Int32) {
    let s = Session.current
    let input = s.demo ? s.autopilot.input(for: s.game)
        : Input(move: Vec2(moveX, moveY), held: Buttons(rawValue: UInt16(truncatingIfNeeded: held)))
    s.game.update(input)
    s.world?.step()
    s.view.interface.looks.step(s.game.phase)
}

@_expose(wasm, "render") @_cdecl("render")
func render() -> UnsafeMutablePointer<UInt32> {
    Session.current.view.render()
    Session.current.export()
    return Session.pixels
}

// MARK: - The two looks

/// The page can draw both, and starts with this one.
@_expose(wasm, "offerLooks") @_cdecl("offerLooks")
func offerLooks(lowPoly: Int32) { Session.current.view.interface.looks.offer(lowPoly: lowPoly != 0, Session.current.game.phase) }
/// The page cannot draw triangles, or not any more.
@_expose(wasm, "onlyPixels") @_cdecl("onlyPixels") func onlyPixels() { Session.current.view.interface.looks.onlyPixels() }
@_expose(wasm, "changeLook") @_cdecl("changeLook") func changeLook() { Session.current.view.interface.looks.change() }
/// Which one is chosen: 1 for low poly.
@_expose(wasm, "lowPoly") @_cdecl("lowPoly") func lowPoly() -> Int32 { Session.current.view.interface.looks.lowPoly ? 1 : 0 }
/// What to draw: 1 for the pixel art, 2 for the triangles, 3 for both, with the seam between them.
@_expose(wasm, "looks") @_cdecl("looks")
func looks() -> Int32 {
    let shows = Session.current.view.interface.looks.shows
    return (shows.pixels ? 1 : 0) + (shows.triangles ? 2 : 0)
}
/// Where the pixel art ends, in game pixels.
@_expose(wasm, "seamTop") @_cdecl("seamTop") func seamTop() -> Int32 { Int32(Session.current.view.interface.seam.top) }
@_expose(wasm, "seamBottom") @_cdecl("seamBottom") func seamBottom() -> Int32 { Int32(Session.current.view.interface.seam.bottom) }

// MARK: - Low poly

/// Gets the world of triangles ready. Returns 1 if it is a new one, and whatever was kept for the old one can go.
@_expose(wasm, "openScene") @_cdecl("openScene")
func openScene() -> Int32 {
    let s = Session.current
    guard s.world == nil else { return 0 }
    s.world = LowPolyRenderer(s.game)
    return 1
}

/// Whoever kept the triangles has lost them.
@_expose(wasm, "closeScene") @_cdecl("closeScene") func closeScene() { Session.current.world = nil }

/// Only the interface, as RGBA bytes.
@_expose(wasm, "renderInterface") @_cdecl("renderInterface")
func renderInterface() -> UnsafeMutablePointer<UInt32> {
    let view = Session.current.view
    view.renderInterface()
    view.layers.ui.withUnsafeBufferPointer { src in
        for i in 0..<src.count {
            let c = src[i]
            Session.pixels[i] = (c & 0xFF00_FF00) | (c >> 16 & 0xFF) | (c & 0xFF) << 16
        }
    }
    return Session.pixels
}

/// Puts a frame together. What to do with it is in the functions below, until the next call.
@_expose(wasm, "sceneFrame") @_cdecl("sceneFrame")
func sceneFrame(blend: Float, width: Int32, height: Int32, zoom: Int32) {
    let s = Session.current
    guard let world = s.world else { return }
    world.frame(blend: blend, width: Int(width), height: Int(height), zoom: Int(zoom), dim: s.view.interface.worldDim)
    s.uploads = world.takeUploads()
    s.draws.removeAll(keepingCapacity: true)
    for d in world.draws { s.draws += [d.pass.rawValue, Int32(d.slot), Int32(d.first), Int32(d.count)] }
}

@_expose(wasm, "uploadCount") @_cdecl("uploadCount") func uploadCount() -> Int32 { Int32(Session.current.uploads.count) }
@_expose(wasm, "uploadSlot") @_cdecl("uploadSlot") func uploadSlot(_ i: Int32) -> Int32 { Int32(Session.current.uploads[Int(i)].slot) }
@_expose(wasm, "uploadBytes") @_cdecl("uploadBytes")
func uploadBytes(_ i: Int32) -> Int32 { Int32(Session.current.uploads[Int(i)].vertices.count * MemoryLayout<Vertex>.stride) }
// Nothing touches these arrays before the page has read them, so the pointers stay good for that long.
@_expose(wasm, "uploadData") @_cdecl("uploadData")
func uploadData(_ i: Int32) -> UnsafeRawPointer? { Session.current.uploads[Int(i)].vertices.withUnsafeBytes { $0.baseAddress } }
/// Four numbers for each: pass, slot, first vertex and how many.
@_expose(wasm, "drawCount") @_cdecl("drawCount") func drawCount() -> Int32 { Int32(Session.current.draws.count / 4) }
@_expose(wasm, "drawData") @_cdecl("drawData")
func drawData() -> UnsafeRawPointer? { Session.current.draws.withUnsafeBytes { $0.baseAddress } }
@_expose(wasm, "uniformCount") @_cdecl("uniformCount") func uniformCount() -> Int32 { Int32(Shaders.uniformCount * 4) }
@_expose(wasm, "uniformData") @_cdecl("uniformData")
func uniformData() -> UnsafeRawPointer? { Session.current.world?.uniforms.withUnsafeBytes { $0.baseAddress } }
@_expose(wasm, "shadowSize") @_cdecl("shadowSize") func shadowSize() -> Int32 { Int32(LowPolyRenderer.shadowSize) }

/// 0 and 1 are the two shaders for shadows, 2 and 3 those for everything else, and 4 takes the place of 3 for what may turn to glass.
@_expose(wasm, "shaderText") @_cdecl("shaderText")
func shaderText(_ i: Int32) -> UnsafeMutablePointer<UInt8> {
    Exchange.write(Array([Shaders.shadowVertex, Shaders.shadowFragment, Shaders.vertex, Shaders.fragment, Shaders.glassFragment][Int(i)].utf8))
}

// MARK: - Cheats and measuring

@_expose(wasm, "allowCheats") @_cdecl("allowCheats")
func allowCheats() { Session.current.game.showsCheats = true }
/// What the player touched last: 0 for the keyboard, 1 for a gamepad, 2 for the screen.
@_expose(wasm, "useControls") @_cdecl("useControls") func useControls(_ kind: Int32) { Session.current.game.controls = Game.Controls(rawValue: kind) ?? .keyboard }
/// How much of the view is hidden at its edges, in game pixels.
@_expose(wasm, "keepClear") @_cdecl("keepClear")
func keepClear(left: Int32, right: Int32, top: Int32) { Session.current.view.interface.hidden = (Int(left), Int(right), Int(top)) }
/// Which buttons a finger needs, added up: 1 while the player can act, 2 near something to use, 4 with a potion.
@_expose(wasm, "touchState") @_cdecl("touchState")
func touchState() -> Int32 {
    let i = Session.current.view.interface
    return (i.acts ? 1 : 0) + (i.canUse ? 2 : 0) + (i.hasPotion ? 4 : 0)
}
/// A finger came down at this game pixel, where there are no buttons. Returns the raw value of `Buttons`, or -1 to change the look.
@_expose(wasm, "tap") @_cdecl("tap")
func tap(x: Int32, y: Int32) -> Int32 {
    switch Session.current.view.interface.tap(Int(x), Int(y)) {
    case .press(let b): Int32(b.rawValue)
    case .changeLook: -1
    }
}

/// `digit` is the raw value of a `Cheat`.
@_expose(wasm, "cheat") @_cdecl("cheat")
func cheat(digit: Int32) {
    if let c = Cheat(rawValue: Int(digit)) { Session.current.game.cheat(c) }
}

/// Once for every frame shown, with the time since the one before.
@_expose(wasm, "countFrame") @_cdecl("countFrame")
func countFrame(milliseconds: Float) { Session.current.view.interface.meter.add(milliseconds: milliseconds) }

/// World x, world y, player x, player y, in screen pixels.
@_expose(wasm, "offsets") @_cdecl("offsets")
func offsets(blend: Float, scale: Int32) -> UnsafeMutablePointer<Float> {
    let o = Session.current.view.placement(blend: blend, scale: Int(scale))
    Session.offsets[0] = o.world.x
    Session.offsets[1] = o.world.y
    Session.offsets[2] = o.player.x
    Session.offsets[3] = o.player.y
    return Session.offsets
}

/// Passes new sound effects to the synth. Called even while there is no audio,
/// so that effects do not pile up and play all at once later.
@_expose(wasm, "collectSounds") @_cdecl("collectSounds")
func collectSounds(audible: Int32) {
    let s = Session.current
    s.synth.setMood(s.game.mood)
    for sound in s.game.drainSounds() where audible != 0 { s.synth.trigger(sound) }
}

@_expose(wasm, "audio") @_cdecl("audio")
func audio(count: Int32) -> UnsafeMutablePointer<Float> {
    let out = Session.current.synth.render(min(Int(count), Session.maxSamples))
    Session.samples.update(from: out, count: out.count)
    return Session.samples
}

/// Takes the window in screen pixels and returns how many of them a game pixel covers.
/// Afterwards, the sizes below may have changed.
@_expose(wasm, "fit") @_cdecl("fit")
func fit(width: Int32, height: Int32) -> Int32 {
    Int32(Session.current.view.fit(width: Int(width), height: Int(height)))
}

// MARK: - The sprite page

private enum Gallery {
    nonisolated(unsafe) static let catalog = Catalog()
    nonisolated(unsafe) static let text = UnsafeMutablePointer<UInt8>.allocate(capacity: 512)
    nonisolated(unsafe) static let pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: 400 * 400)
    nonisolated(unsafe) static var size: (width: Int, height: Int) = (0, 0)
}

@_expose(wasm, "spriteCount") @_cdecl("spriteCount") func spriteCount() -> Int32 { Int32(Gallery.catalog.entries.count) }
@_expose(wasm, "spriteLooks") @_cdecl("spriteLooks") func spriteLooks(_ i: Int32) -> Int32 { Int32(Gallery.catalog.entries[Int(i)].looks) }
@_expose(wasm, "spriteSteps") @_cdecl("spriteSteps") func spriteSteps(_ i: Int32) -> Int32 { Int32(Gallery.catalog.entries[Int(i)].steps) }

/// Group, name, source name and the parts a theme can replace, one per line, ending in a zero.
@_expose(wasm, "spriteText") @_cdecl("spriteText")
func spriteText(_ i: Int32) -> UnsafeMutablePointer<UInt8> {
    let e = Gallery.catalog.entries[Int(i)]
    var n = 0
    var parts = ""
    for p in e.parts { parts += " " + p }
    for part in [e.group, "\n", e.name, "\n", e.code, "\n", parts] {
        for c in part.utf8 where n < 511 { Gallery.text[n] = c; n += 1 }
    }
    Gallery.text[n] = 0
    return Gallery.text
}

/// Draws one picture as RGBA bytes. Its size is in the two functions below.
@_expose(wasm, "sprite") @_cdecl("sprite")
func sprite(_ i: Int32, look: Int32, step: Int32) -> UnsafeMutablePointer<UInt32> {
    let p = Gallery.catalog.picture(Int(i), look: Int(look), step: Int(step))
    Gallery.size = (p.width, p.height)
    for k in 0..<p.pixels.count {
        let c = p.pixels[k]
        Gallery.pixels[k] = (c & 0xFF00_FF00) | (c >> 16 & 0xFF) | (c & 0xFF) << 16
    }
    return Gallery.pixels
}
@_expose(wasm, "spriteWidth") @_cdecl("spriteWidth") func spriteWidth() -> Int32 { Int32(Gallery.size.width) }
@_expose(wasm, "spriteHeight") @_cdecl("spriteHeight") func spriteHeight() -> Int32 { Int32(Gallery.size.height) }

@_expose(wasm, "viewWidth") @_cdecl("viewWidth") func viewWidth() -> Int32 { Int32(Session.current.view.layers.width) }
@_expose(wasm, "viewHeight") @_cdecl("viewHeight") func viewHeight() -> Int32 { Int32(Session.current.view.layers.height) }
@_expose(wasm, "layerWidth") @_cdecl("layerWidth") func layerWidth() -> Int32 { Int32(Session.current.view.layers.layerWidth) }
@_expose(wasm, "layerHeight") @_cdecl("layerHeight") func layerHeight() -> Int32 { Int32(Session.current.view.layers.layerHeight) }

// MARK: - Themes

/// Text goes in and out through one buffer, which moves when it has to grow.
private enum Exchange {
    nonisolated(unsafe) static var buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
    nonisolated(unsafe) static var capacity = 1, length = 0

    static func reserve(_ bytes: Int) {
        guard bytes > capacity else { return }
        buffer.deallocate()
        buffer = .allocate(capacity: bytes)
        capacity = bytes
    }
    static func read(_ count: Int32) -> [UInt8] { Array(UnsafeBufferPointer(start: buffer, count: Int(count))) }
    static func write(_ bytes: [UInt8]) -> UnsafeMutablePointer<UInt8> {
        reserve(bytes.count)
        bytes.withUnsafeBufferPointer { b in for i in 0..<b.count { buffer[i] = b[i] } }
        length = bytes.count
        return buffer
    }
}

/// Where the page puts text before it calls `useTheme` or `loadSong`.
@_expose(wasm, "textBuffer") @_cdecl("textBuffer")
func textBuffer(bytes: Int32) -> UnsafeMutablePointer<UInt8> {
    Exchange.reserve(Int(bytes))
    return Exchange.buffer
}
/// How long the text is that the last of the functions below returned.
@_expose(wasm, "textLength") @_cdecl("textLength") func textLength() -> Int32 { Int32(Exchange.length) }

/// Has to come before anything else. Returns what is wrong with the theme, one problem per line.
@_expose(wasm, "useTheme") @_cdecl("useTheme")
func useTheme(count: Int32) -> UnsafeMutablePointer<UInt8> {
    Theme.current = Theme(Exchange.read(count))
    Theme.drawEverything()
    var out: [UInt8] = []
    for p in Theme.current.problems { out.append(contentsOf: p.utf8); out.append(10) }
    return Exchange.write(out)
}

@_expose(wasm, "themeTemplate") @_cdecl("themeTemplate")
func themeTemplate() -> UnsafeMutablePointer<UInt8> { Exchange.write(Theme.template()) }

// MARK: - Saving

/// Whether the page can keep the journey. The game only promises it if so.
@_expose(wasm, "savesItself") @_cdecl("savesItself") func savesItself(_ yes: Int32) { Session.current.view.interface.savesItself = yes != 0 }

/// Instead of `start`, with a save in the text buffer. Returns 0 if it cannot be read.
@_expose(wasm, "resume") @_cdecl("resume")
func resume(count: Int32) -> Int32 {
    guard let game = Game(saved: Exchange.read(count)) else { return 0 }
    Session.current = Session(game, demo: false)
    return 1
}
/// Whether the player gave up the saved journey. The page then calls `start` and `begin`.
@_expose(wasm, "wantsNewGame") @_cdecl("wantsNewGame") func wantsNewGame() -> Int32 { Session.current.game.wantsNewGame ? 1 : 0 }
@_expose(wasm, "begin") @_cdecl("begin") func begin() { Session.current.game.begin() }

/// The journey as text if it is time to save it, or `now` in any case. Otherwise, the text is empty.
@_expose(wasm, "save") @_cdecl("save")
func save(now: Int32) -> UnsafeMutablePointer<UInt8> {
    let game = Session.current.game
    return Exchange.write(now != 0 ? game.save() : game.saveIfDue() ?? [])
}

// MARK: - The music page

private enum Player {
    nonisolated(unsafe) static var jukebox = Jukebox()
}

/// Returns what is wrong with the song, or nothing.
@_expose(wasm, "loadSong") @_cdecl("loadSong")
func loadSong(count: Int32) -> UnsafeMutablePointer<UInt8> { Exchange.write(Array((Player.jukebox.load(Exchange.read(count)) ?? "").utf8)) }

@_expose(wasm, "playSong") @_cdecl("playSong")
func playSong(position: Int32, row: Int32, looping: Int32) { Player.jukebox.play(position: Int(position), row: Int(row), looping: looping != 0) }
@_expose(wasm, "stopSong") @_cdecl("stopSong") func stopSong() { Player.jukebox.stop() }
@_expose(wasm, "playNote") @_cdecl("playNote")
func playNote(note: Int32, instrument: Int32) { Player.jukebox.audition(note: Int(note), instrument: Int(instrument)) }
@_expose(wasm, "songPlace") @_cdecl("songPlace") func songPlace() -> Int32 { Int32(Player.jukebox.place) }

@_expose(wasm, "songAudio") @_cdecl("songAudio")
func songAudio(count: Int32) -> UnsafeMutablePointer<Float> {
    let out = Player.jukebox.render(min(Int(count), Session.maxSamples))
    Session.samples.update(from: out, count: out.count)
    return Session.samples
}
