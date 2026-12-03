import CSDL2
import EmberwickCore

let options = Options(arguments())

if options.exportTheme {
    writeOut(Theme.template())
    leave(0)
}
if !options.themes.isEmpty {
    var text: [UInt8] = []
    for file in options.themes {
        guard let data = read(file) else {
            complain("Cannot read \(file)")
            leave(2)
        }
        text += data + [10, 10]
    }
    Theme.current = Theme(text)
    Theme.drawEverything()
    for p in Theme.current.problems { complain("Theme: \(p)") }
}

// The autopilot's journeys are not worth keeping, and must not replace the player's.
let keeps = options.headlessDir == nil && !options.demo
let store = keeps ? SaveFile("save.txt") : nil
/// The look that was chosen last. It belongs to the player and not to the journey, so a new game keeps it.
let lookStore = keeps ? SaveFile("look.txt") : nil
var game = store?.read().flatMap { Game(saved: $0) } ?? Game(seed: options.seed, size: options.size)
var view = PixelRenderer(game)
/// Made when it is first wanted.
var world: LowPolyRenderer?
var autopilot = Autopilot()

do throws(GraphicsError) {
    if let dir = options.headlessDir {
        makeFolder(dir)
        let platform = options.lowPoly ? try Platform(title: "Emberwick", muted: true, hidden: true) : nil
        if platform != nil {
            world = LowPolyRenderer(game)
            view.interface.looks.offer(lowPoly: true, game.phase)
        }
        for i in 0..<options.frames {
            game.update(autopilot.input(for: game))
            _ = game.drainSounds()
            world?.step()
            view.interface.looks.step(game.phase)
            if i % options.every == 0 {
                let number = String(i)
                let name = dir + "/frame" + String(repeating: "0", count: max(0, 6 - number.count)) + number + ".bmp"
                func keep(_ picture: [UInt8]) throws(GraphicsError) {
                    guard write(picture, to: name) else { throw GraphicsError("Cannot write \(name)") }
                }
                if let platform, let world {
                    let zoom = 3, w = Game.width * zoom, h = Game.height * zoom
                    platform.graphics.refresh(view)
                    world.frame(blend: 1, width: w, height: h, zoom: zoom, dim: view.interface.worldDim)
                    let pixels = platform.graphics.capture(view, world, scale: zoom, width: Int32(w), height: Int32(h))
                    try keep(encodeBMP(pixels, width: w, height: h))
                    continue
                }
                view.render()
                try keep(encodeBMP(view.snapshot(), width: view.layers.width, height: view.layers.height))
            }
        }
        leave(0)
    }
    let platform = try Platform(title: "Emberwick", muted: options.mute)
    let ticksPerSecond = Double(SDL_GetPerformanceFrequency())
    let step = 1.0 / 60
    var last = SDL_GetPerformanceCounter()
    var accumulator = step
    var presented = last

    game.showsCheats = options.cheats
    view.interface.looks.offer(lowPoly: options.lowPoly || lookStore?.read() == Array("3d".utf8), game.phase)
    view.interface.savesItself = store != nil
    var shown = (pixels: false, triangles: false)

    while !platform.quit {
        platform.pumpEvents()
        for d in platform.drainDigits() where options.cheats { Cheat(rawValue: d).map(game.cheat) }
        let now = SDL_GetPerformanceCounter()
        // After a stall (window drag, sleep), drop time instead of fast-forwarding.
        accumulator = min(accumulator + Double(now - last) / ticksPerSecond, step * 5)
        last = now

        if platform.drainSwap() {
            view.interface.looks.change()
            lookStore?.write(Array((view.interface.looks.lowPoly ? "3d" : "pixels").utf8))
        }
        var stepped = false
        while accumulator >= step {
            accumulator -= step
            game.controls = platform.usesPad ? .pad : .keyboard
            game.update(options.demo ? autopilot.input(for: game) : platform.input())
            // It keeps up even while it is not shown, so that it is in the right place when it is.
            world?.step()
            view.interface.looks.step(game.phase)
            stepped = true
            if game.wantsNewGame {
                game = Game(seed: options.seed, size: options.size)
                game.showsCheats = options.cheats
                game.begin()
                let old = view.interface
                view = PixelRenderer(game)
                view.interface.carryOn(from: old)
                world = old.looks.shows.triangles ? LowPolyRenderer(game) : nil
                platform.graphics.forgetScene()
            }
        }
        if let store, let journey = game.saveIfDue() { view.interface.savesItself = store.write(journey) }
        platform.pumpAudio(game.drainSounds(), mood: game.mood)
        let shows = view.interface.looks.shows
        if shows.triangles && world == nil { world = LowPolyRenderer(game) }
        if platform.fit(view) || stepped || shown != shows { platform.graphics.refresh(view) }
        shown = shows
        // Present on every refresh, blending between the last two steps.
        platform.present(view, world, blend: Float(accumulator / step))
        let done = SDL_GetPerformanceCounter()
        view.interface.meter.add(milliseconds: Float(Double(done - presented) / ticksPerSecond * 1000))
        presented = done
        // Vsync normally paces this loop, but not while the window is hidden.
        if Double(SDL_GetPerformanceCounter() - now) / ticksPerSecond < 0.002 { SDL_Delay(2) }
    }
    if let store, case let journey = game.save(), !journey.isEmpty { store.write(journey) }
    platform.shutdown()
} catch {
    failToStart("Emberwick could not start. \(error.description)")
}
