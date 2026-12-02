import EmberwickCore

// The browser's counterpart to the SDL layer. JavaScript calls these functions
// and reads the results straight out of WebAssembly memory. The page has one
// thread, which is what makes the `nonisolated(unsafe)` state below safe.

/// One running game, plus buffers whose addresses never change.
private final class Session {
    nonisolated(unsafe) static var current = Session(seed: 7, size: nil, demo: false)

    let game: Game
    let demo: Bool
    var autopilot = Autopilot()
    var synth = Synth()

    static let maxSamples = 4096
    nonisolated(unsafe) static let samples = UnsafeMutablePointer<Float>.allocate(capacity: maxSamples)
    nonisolated(unsafe) static let offsets = UnsafeMutablePointer<Float>.allocate(capacity: 4)
    private static let maxLayer = (Game.maxWidth + 2 * Game.margin) * (Game.maxHeight + 2 * Game.margin)
    /// Back, player and front layers, then the interface, as RGBA bytes.
    nonisolated(unsafe) static let pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: maxLayer * 3 + Game.maxWidth * Game.maxHeight)

    init(seed: UInt64, size: Int?, demo: Bool) {
        game = Game(seed: seed, size: size)
        game.showsQuitKey = false
        self.demo = demo
    }

    func export() {
        var out = Self.pixels
        for layer in [game.layers.back, game.layers.player, game.layers.front, game.layers.ui] {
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
    Session.current = Session(seed: UInt64(seed), size: size > 0 ? Int(size) : nil, demo: demo != 0)
}

/// Advances one sixtieth of a second. `held` uses the raw values of `Buttons`.
@_expose(wasm, "step") @_cdecl("step")
func step(moveX: Float, moveY: Float, held: Int32) {
    let s = Session.current
    let input = s.demo ? s.autopilot.input(for: s.game)
        : Input(move: Vec2(moveX, moveY), held: Buttons(rawValue: UInt16(truncatingIfNeeded: held)))
    s.game.update(input)
}

@_expose(wasm, "render") @_cdecl("render")
func render() -> UnsafeMutablePointer<UInt32> {
    Session.current.game.render()
    Session.current.export()
    return Session.pixels
}

@_expose(wasm, "allowCheats") @_cdecl("allowCheats")
func allowCheats() { Session.current.game.showsCheats = true }

/// `digit` is the raw value of a `Cheat`.
@_expose(wasm, "cheat") @_cdecl("cheat")
func cheat(digit: Int32) {
    if let c = Cheat(rawValue: Int(digit)) { Session.current.game.cheat(c) }
}

@_expose(wasm, "setFPS") @_cdecl("setFPS")
func setFPS(_ fps: Int32) { Session.current.game.fps = Int(fps) }

/// World x, world y, player x, player y, in screen pixels.
@_expose(wasm, "offsets") @_cdecl("offsets")
func offsets(blend: Float, scale: Int32) -> UnsafeMutablePointer<Float> {
    let o = Session.current.game.placement(blend: blend, scale: Int(scale))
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
    Int32(Session.current.game.fit(width: Int(width), height: Int(height)))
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

/// Group, name and source name, one per line, ending in a zero.
@_expose(wasm, "spriteText") @_cdecl("spriteText")
func spriteText(_ i: Int32) -> UnsafeMutablePointer<UInt8> {
    let e = Gallery.catalog.entries[Int(i)]
    var n = 0
    for part in [e.group, "\n", e.name, "\n", e.code] {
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

@_expose(wasm, "viewWidth") @_cdecl("viewWidth") func viewWidth() -> Int32 { Int32(Session.current.game.layers.width) }
@_expose(wasm, "viewHeight") @_cdecl("viewHeight") func viewHeight() -> Int32 { Int32(Session.current.game.layers.height) }
@_expose(wasm, "layerWidth") @_cdecl("layerWidth") func layerWidth() -> Int32 { Int32(Session.current.game.layers.layerWidth) }
@_expose(wasm, "layerHeight") @_cdecl("layerHeight") func layerHeight() -> Int32 { Int32(Session.current.game.layers.layerHeight) }
