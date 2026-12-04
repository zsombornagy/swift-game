import EmberwickCore

// The browser's counterpart to the SDL layer. JavaScript calls these functions
// and reads the results straight out of WebAssembly memory. The page has one
// thread, which is what makes the `nonisolated(unsafe)` state below safe.

/// One running game, plus buffers whose addresses never change.
private enum Page {
    nonisolated(unsafe) static var session = Session(Session.Options(seed: 7))
    nonisolated(unsafe) static var uploads: [(slot: Int, vertices: [Vertex])] = []
    nonisolated(unsafe) static var draws: [Int32] = []
    /// What the page has kept, until `start` takes it.
    nonisolated(unsafe) static var files: [[UInt8]] = []

    static let maxSamples = 4096
    nonisolated(unsafe) static let samples = UnsafeMutablePointer<Float>.allocate(capacity: maxSamples)
    nonisolated(unsafe) static let offsets = UnsafeMutablePointer<Float>.allocate(capacity: 4)
    private static let maxLayer = (Game.maxWidth + 2 * PixelRenderer.margin) * (Game.maxHeight + 2 * PixelRenderer.margin)
    /// Back, player and front layers, then the interface, as RGBA bytes.
    nonisolated(unsafe) static let pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: maxLayer * 3 + Game.maxWidth * Game.maxHeight)

    static func export(_ layers: [[UInt32]]) {
        var out = pixels
        for layer in layers {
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

// MARK: - The session

/// Starts over, with the files that were given before. `seed` is for the first new island, and with `same` for all of them.
/// `size` is the width of new islands in tiles, or 0 for the usual one. `uses` is what the player has: 0 for the keyboard, 1 for a
/// gamepad, 2 for the screen.
@_expose(wasm, "start") @_cdecl("start")
func start(seed: UInt32, same: Int32, size: Int32, demo: Int32, cheats: Int32, uses: Int32) {
    var o = Session.Options(seed: UInt64(seed))
    o.sameSeed = same != 0
    o.size = size > 0 ? Int(size) : nil
    o.demo = demo != 0
    o.cheats = cheats != 0
    Page.session = Session(o, files: Page.files, uses: Controls.Kind(rawValue: uses) ?? .keyboard)
    Page.session.abilities.isPage = true
    Page.session.abilities.hasKeyboard = true
    Page.files = []
}
/// Straight into a journey, without the menu.
@_expose(wasm, "begin") @_cdecl("begin") func begin() { Page.session.begin() }
/// Whether the page can fill the screen when it is asked to.
@_expose(wasm, "fillsScreen") @_cdecl("fillsScreen") func fillsScreen(_ yes: Int32) { Page.session.abilities.fillsScreen = yes != 0 }

/// Advances one sixtieth of a second.
@_expose(wasm, "step") @_cdecl("step") func step() { Page.session.step() }

/// What only the page can do: 1 to try the triangles again, 2 to fill the screen or stop it, and 0 for nothing more.
@_expose(wasm, "takeRequest") @_cdecl("takeRequest") func takeRequest() -> Int32 { Page.session.takeRequest()?.rawValue ?? 0 }

// MARK: - Keys, gamepads and fingers

/// `code` is the number of the key in USB. Returns whether the game has a use for it.
@_expose(wasm, "pressKey") @_cdecl("pressKey") func pressKey(_ code: Int32) -> Int32 { Page.session.press(key: UInt8(truncatingIfNeeded: code)) ? 1 : 0 }
@_expose(wasm, "releaseKey") @_cdecl("releaseKey") func releaseKey(_ code: Int32) { Page.session.release(key: UInt8(truncatingIfNeeded: code)) }
@_expose(wasm, "releaseKeys") @_cdecl("releaseKeys") func releaseKeys() { Page.session.releaseKeys() }
/// What is printed on a key, as a character of Unicode.
@_expose(wasm, "labelKey") @_cdecl("labelKey")
func labelKey(_ code: Int32, _ character: Int32) { Page.session.label(key: UInt8(truncatingIfNeeded: code), UInt32(truncatingIfNeeded: character)) }
/// How a gamepad is now. A bit of `buttons` is a `PadButton`.
@_expose(wasm, "pad") @_cdecl("pad")
func pad(_ id: Int32, buttons: Int32, x: Float, y: Float) { Page.session.update(pad: Int(id), buttons: UInt32(bitPattern: buttons), stick: Vec2(x, y)) }
@_expose(wasm, "removePad") @_cdecl("removePad") func removePad(_ id: Int32) { Page.session.remove(pad: Int(id)) }
/// The thumbs on the screen, as they are now. `held` uses the raw values of `Buttons`.
@_expose(wasm, "thumbs") @_cdecl("thumbs")
func thumbs(x: Float, y: Float, held: Int32) { Page.session.update(thumbs: Input(move: Vec2(x, y), held: Buttons(rawValue: UInt16(truncatingIfNeeded: held)))) }
@_expose(wasm, "touched") @_cdecl("touched") func touched() { Page.session.touched() }
/// A button on the screen was tapped.
@_expose(wasm, "tapButton") @_cdecl("tapButton") func tapButton(_ b: Int32) { Page.session.tap(Buttons(rawValue: UInt16(truncatingIfNeeded: b))) }
@_expose(wasm, "tapLook") @_cdecl("tapLook") func tapLook() { Page.session.tapLook() }
/// A finger or the mouse came down at this game pixel, where there are no buttons.
@_expose(wasm, "tap") @_cdecl("tap") func tap(x: Int32, y: Int32) { Page.session.tap(x: Int(x), y: Int(y)) }
@_expose(wasm, "point") @_cdecl("point") func point(x: Int32, y: Int32) { Page.session.point(x: Int(x), y: Int(y)) }
/// Whether the mouse means something now.
@_expose(wasm, "takesClicks") @_cdecl("takesClicks") func takesClicks() -> Int32 { Page.session.takesClicks ? 1 : 0 }
/// What the player used last: 0 for the keyboard, 1 for a gamepad, 2 for the screen.
@_expose(wasm, "uses") @_cdecl("uses") func uses() -> Int32 { Page.session.uses.rawValue }
/// Which buttons a finger needs, added up: 1 while the player can act, 2 near something to use, 4 with a potion.
@_expose(wasm, "touchState") @_cdecl("touchState")
func touchState() -> Int32 {
    let i = Page.session.view.interface
    return (i.acts ? 1 : 0) + (i.canUse ? 2 : 0) + (i.hasPotion ? 4 : 0)
}

// MARK: - Drawing

@_expose(wasm, "render") @_cdecl("render")
func render() -> UnsafeMutablePointer<UInt32> {
    let view = Page.session.view
    view.render()
    Page.export([view.layers.back, view.layers.player, view.layers.front, view.layers.ui])
    return Page.pixels
}

// MARK: - The two looks

/// The page can draw both. `lowPoly` is 1 to start with that, and 0 for the look that was chosen last.
@_expose(wasm, "offerLooks") @_cdecl("offerLooks") func offerLooks(lowPoly: Int32) { Page.session.offerLooks(lowPoly: lowPoly != 0 ? true : nil) }
/// After a request: the page can draw triangles after all.
@_expose(wasm, "offerLowPoly") @_cdecl("offerLowPoly") func offerLowPoly() { Page.session.offerLowPoly() }
/// The page cannot draw triangles, or not any more.
@_expose(wasm, "onlyPixels") @_cdecl("onlyPixels") func onlyPixels() { Page.session.view.interface.looks.onlyPixels() }
/// Which one is chosen: 1 for low poly.
@_expose(wasm, "lowPoly") @_cdecl("lowPoly") func lowPoly() -> Int32 { Page.session.view.interface.looks.lowPoly ? 1 : 0 }
/// What to draw: 1 for the pixel art, 2 for the triangles, 3 for both, with the seam between them.
@_expose(wasm, "looks") @_cdecl("looks")
func looks() -> Int32 {
    let shows = Page.session.view.interface.looks.shows
    return (shows.pixels ? 1 : 0) + (shows.triangles ? 2 : 0)
}
/// Where the pixel art ends, in game pixels.
@_expose(wasm, "seamTop") @_cdecl("seamTop") func seamTop() -> Int32 { Int32(Page.session.view.interface.seam.top) }
@_expose(wasm, "seamBottom") @_cdecl("seamBottom") func seamBottom() -> Int32 { Int32(Page.session.view.interface.seam.bottom) }

// MARK: - Low poly

/// Gets the world of triangles ready. Returns 1 if it is a new one, and whatever was kept for the old one can go.
@_expose(wasm, "openScene") @_cdecl("openScene") func openScene() -> Int32 { Page.session.openWorld() ? 1 : 0 }

/// Whoever kept the triangles has lost them.
@_expose(wasm, "closeScene") @_cdecl("closeScene") func closeScene() { Page.session.closeWorld() }

/// Only the interface, as RGBA bytes.
@_expose(wasm, "renderInterface") @_cdecl("renderInterface")
func renderInterface() -> UnsafeMutablePointer<UInt32> {
    let view = Page.session.view
    view.renderInterface()
    Page.export([view.layers.ui])
    return Page.pixels
}

/// Puts a frame together. What to do with it is in the functions below, until the next call.
@_expose(wasm, "sceneFrame") @_cdecl("sceneFrame")
func sceneFrame(blend: Float, width: Int32, height: Int32, zoom: Int32) {
    let s = Page.session
    guard let world = s.world else { return }
    world.frame(blend: blend, width: Int(width), height: Int(height), zoom: Int(zoom), dim: s.view.interface.worldDim, slow: s.view.interface.meter.slow)
    Page.uploads = world.takeUploads()
    Page.draws.removeAll(keepingCapacity: true)
    for d in world.draws { Page.draws += [d.pass.rawValue, Int32(d.slot), Int32(d.first), Int32(d.count)] }
}

@_expose(wasm, "uploadCount") @_cdecl("uploadCount") func uploadCount() -> Int32 { Int32(Page.uploads.count) }
@_expose(wasm, "uploadSlot") @_cdecl("uploadSlot") func uploadSlot(_ i: Int32) -> Int32 { Int32(Page.uploads[Int(i)].slot) }
@_expose(wasm, "uploadBytes") @_cdecl("uploadBytes")
func uploadBytes(_ i: Int32) -> Int32 { Int32(Page.uploads[Int(i)].vertices.count * MemoryLayout<Vertex>.stride) }
// Nothing touches these arrays before the page has read them, so the pointers stay good for that long.
@_expose(wasm, "uploadData") @_cdecl("uploadData")
func uploadData(_ i: Int32) -> UnsafeRawPointer? { Page.uploads[Int(i)].vertices.withUnsafeBytes { $0.baseAddress } }
/// Four numbers for each: pass, slot, first vertex and how many.
@_expose(wasm, "drawCount") @_cdecl("drawCount") func drawCount() -> Int32 { Int32(Page.draws.count / 4) }
@_expose(wasm, "drawData") @_cdecl("drawData")
func drawData() -> UnsafeRawPointer? { Page.draws.withUnsafeBytes { $0.baseAddress } }
/// How large to draw it. It is stretched over the view.
@_expose(wasm, "sceneWidth") @_cdecl("sceneWidth") func sceneWidth() -> Int32 { Int32(Page.session.world?.picture.width ?? 1) }
@_expose(wasm, "sceneHeight") @_cdecl("sceneHeight") func sceneHeight() -> Int32 { Int32(Page.session.world?.picture.height ?? 1) }
@_expose(wasm, "edgeScale") @_cdecl("edgeScale") func edgeScale() -> Int32 { Int32(Page.session.world?.edgeScale ?? 1) }
@_expose(wasm, "uniformCount") @_cdecl("uniformCount") func uniformCount() -> Int32 { Int32(Shaders.uniformCount * 4) }
@_expose(wasm, "uniformData") @_cdecl("uniformData")
func uniformData() -> UnsafeRawPointer? { Page.session.world?.uniforms.withUnsafeBytes { $0.baseAddress } }
@_expose(wasm, "shadowSize") @_cdecl("shadowSize") func shadowSize() -> Int32 { Int32(LowPolyRenderer.shadowSize) }

/// 0 and 1 are the two shaders for shadows, 2 and 3 those for everything else, 4 takes the place of 3 for what may turn to glass, 5 and 6 draw lines, and 7 takes the place of 6 to get ready for that.
@_expose(wasm, "shaderText") @_cdecl("shaderText")
func shaderText(_ i: Int32) -> UnsafeMutablePointer<UInt8> {
    Exchange.write(Array([Shaders.shadowVertex, Shaders.shadowFragment, Shaders.vertex, Shaders.fragment, Shaders.glassFragment, Shaders.linesVertex, Shaders.linesFragment, Shaders.spreadFragment][Int(i)].utf8))
}

// MARK: - Cheats and measuring

/// How much of the view is hidden at its edges, in game pixels.
@_expose(wasm, "keepClear") @_cdecl("keepClear")
func keepClear(left: Int32, right: Int32, top: Int32) { Page.session.view.interface.hidden = (Int(left), Int(right), Int(top)) }

/// `digit` is the raw value of a `Cheat`.
@_expose(wasm, "cheat") @_cdecl("cheat")
func cheat(digit: Int32) {
    if let c = Cheat(rawValue: Int(digit)) { Page.session.game.cheat(c) }
}

/// Once for every frame shown, with the time since the one before.
@_expose(wasm, "countFrame") @_cdecl("countFrame")
func countFrame(milliseconds: Float) { Page.session.view.interface.meter.add(milliseconds: milliseconds) }

/// World x, world y, player x, player y, in screen pixels.
@_expose(wasm, "offsets") @_cdecl("offsets")
func offsets(blend: Float, scale: Int32) -> UnsafeMutablePointer<Float> {
    let o = Page.session.view.placement(blend: blend, scale: Int(scale))
    Page.offsets[0] = o.world.x
    Page.offsets[1] = o.world.y
    Page.offsets[2] = o.player.x
    Page.offsets[3] = o.player.y
    return Page.offsets
}

/// Passes new sound effects to the synth. Called even while there is no audio,
/// so that effects do not pile up and play all at once later.
@_expose(wasm, "collectSounds") @_cdecl("collectSounds") func collectSounds(audible: Int32) { Page.session.collectSounds(audible: audible != 0) }
/// Whether the player turned the sound off.
@_expose(wasm, "muted") @_cdecl("muted") func muted() -> Int32 { Page.session.synth.muted ? 1 : 0 }

@_expose(wasm, "audio") @_cdecl("audio")
func audio(count: Int32) -> UnsafeMutablePointer<Float> {
    let out = Page.session.synth.render(min(Int(count), Page.maxSamples))
    Page.samples.update(from: out, count: out.count)
    return Page.samples
}

/// Takes the window in screen pixels and returns how many of them a game pixel covers.
/// Afterwards, the sizes below may have changed.
@_expose(wasm, "fit") @_cdecl("fit")
func fit(width: Int32, height: Int32) -> Int32 {
    Page.session.fit(width: Int(width), height: Int(height))
    return Int32(Page.session.scale)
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

@_expose(wasm, "viewWidth") @_cdecl("viewWidth") func viewWidth() -> Int32 { Int32(Page.session.view.layers.width) }
@_expose(wasm, "viewHeight") @_cdecl("viewHeight") func viewHeight() -> Int32 { Int32(Page.session.view.layers.height) }
@_expose(wasm, "layerWidth") @_cdecl("layerWidth") func layerWidth() -> Int32 { Int32(Page.session.view.layers.layerWidth) }
@_expose(wasm, "layerHeight") @_cdecl("layerHeight") func layerHeight() -> Int32 { Int32(Page.session.view.layers.layerHeight) }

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

// MARK: - Files

/// What the page keeps between two visits. The names come from `Session.files`.
@_expose(wasm, "fileCount") @_cdecl("fileCount") func fileCount() -> Int32 { Int32(Session.files.count) }
@_expose(wasm, "fileName") @_cdecl("fileName") func fileName(_ i: Int32) -> UnsafeMutablePointer<UInt8> { Exchange.write(Array(Session.files[Int(i)].utf8)) }

/// Before `start`, one after the other: each file, from the text buffer. One that is missing is empty.
@_expose(wasm, "giveFile") @_cdecl("giveFile") func giveFile(count: Int32) { Page.files.append(Exchange.read(count)) }

/// Which file has to be kept now, or -1. Its text is where `fileText` says, and an empty one is not needed any more. `now` saves in any case.
@_expose(wasm, "takeFile") @_cdecl("takeFile")
func takeFile(now: Int32) -> Int32 {
    if now != 0 { Page.session.saveNow() }
    guard let (k, text) = Page.session.takeFile() else { return -1 }
    _ = Exchange.write(text)
    return Int32(k)
}
@_expose(wasm, "fileText") @_cdecl("fileText") func fileText() -> UnsafeMutablePointer<UInt8> { Exchange.buffer }
/// Whether the page can keep files. The game only promises it if so.
@_expose(wasm, "keptFile") @_cdecl("keptFile") func keptFile(_ yes: Int32) { Page.session.kept(yes != 0) }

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
    let out = Player.jukebox.render(min(Int(count), Page.maxSamples))
    Page.samples.update(from: out, count: out.count)
    return Page.samples
}
