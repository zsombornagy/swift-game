import CSDL2
import EmberwickCore
import Foundation

let options = Options(Array(CommandLine.arguments.dropFirst()))

if options.exportTheme {
    FileHandle.standardOutput.write(Data(Theme.template()))
    exit(0)
}
if !options.themes.isEmpty {
    var text: [UInt8] = []
    for file in options.themes {
        guard let data = FileManager.default.contents(atPath: file) else {
            FileHandle.standardError.write(Data("Cannot read \(file)\n".utf8))
            exit(2)
        }
        text += Array(data) + [10, 10]
    }
    Theme.current = Theme(text)
    Theme.drawEverything()
    for p in Theme.current.problems { FileHandle.standardError.write(Data("Theme: \(p)\n".utf8)) }
}

// The autopilot's journeys are not worth keeping, and must not replace the player's.
let store = options.headlessDir == nil && !options.demo ? SaveFile() : nil
var game = store?.read().flatMap { Game(saved: $0) } ?? Game(seed: options.seed, size: options.size)
var view = PixelRenderer(game)
/// Made when it is first wanted.
var world: LowPolyRenderer?
var autopilot = Autopilot()

if let dir = options.headlessDir {
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let platform = options.lowPoly ? try Platform(title: "Emberwick", muted: true, hidden: true) : nil
    if platform != nil { world = LowPolyRenderer(game) }
    for i in 0..<options.frames {
        game.update(autopilot.input(for: game))
        _ = game.drainSounds()
        world?.step()
        if i % options.every == 0 {
            let name = String(format: "%@/frame%06d.bmp", dir, i)
            if let platform, let world {
                let zoom = 3, w = Game.width * zoom, h = Game.height * zoom
                view.renderInterface()
                platform.graphics.uploadInterface(view.layers)
                world.frame(blend: 1, width: w, height: h, zoom: zoom, dim: view.interface.worldDim)
                let pixels = platform.graphics.capture(world, view, scale: zoom, width: Int32(w), height: Int32(h))
                try Data(encodeBMP(pixels, width: w, height: h)).write(to: URL(fileURLWithPath: name))
                continue
            }
            view.render()
            try Data(encodeBMP(view.snapshot(), width: view.layers.width, height: view.layers.height)).write(to: URL(fileURLWithPath: name))
        }
    }
    exit(0)
}

do {
    let platform = try Platform(title: "Emberwick", muted: options.mute)
    let ticksPerSecond = Double(SDL_GetPerformanceFrequency())
    let step = 1.0 / 60
    var last = SDL_GetPerformanceCounter()
    var accumulator = step
    var presented = last

    game.showsCheats = options.cheats
    var lowPoly = options.lowPoly, shown = !lowPoly

    while !platform.quit {
        platform.pumpEvents()
        for d in platform.drainDigits() where options.cheats { Cheat(rawValue: d).map(game.cheat) }
        let now = SDL_GetPerformanceCounter()
        // After a stall (window drag, sleep), drop time instead of fast-forwarding.
        accumulator = min(accumulator + Double(now - last) / ticksPerSecond, step * 5)
        last = now

        if platform.drainSwap() { lowPoly.toggle() }
        if lowPoly && world == nil { world = LowPolyRenderer(game) }
        var stepped = false
        while accumulator >= step {
            accumulator -= step
            game.update(options.demo ? autopilot.input(for: game) : platform.input())
            // It keeps up even while it is not shown, so that it is in the right place when it is.
            world?.step()
            stepped = true
            if game.wantsNewGame {
                game = Game(seed: options.seed, size: options.size)
                game.showsCheats = options.cheats
                game.begin()
                let meter = view.interface.meter
                view = PixelRenderer(game)
                view.interface.meter = meter
                world = lowPoly ? LowPolyRenderer(game) : nil
                platform.graphics.forgetScene()
            }
        }
        if let store, let journey = game.saveIfDue() { store.write(journey) }
        platform.pumpAudio(game.drainSounds(), mood: game.mood)
        let fresh = platform.fit(view) || stepped || shown != lowPoly
        shown = lowPoly
        // Present on every refresh, blending between the last two steps.
        let blend = Float(accumulator / step)
        if lowPoly, let world {
            if fresh {
                view.renderInterface()
                platform.graphics.uploadInterface(view.layers)
            }
            platform.present(world, view, blend: blend)
        } else {
            if fresh {
                view.render()
                platform.graphics.upload(view.layers)
            }
            platform.present(view, blend: blend)
        }
        let done = SDL_GetPerformanceCounter()
        view.interface.meter.add(milliseconds: Float(Double(done - presented) / ticksPerSecond * 1000))
        presented = done
        // Vsync normally paces this loop, but not while the window is hidden.
        if Double(SDL_GetPerformanceCounter() - now) / ticksPerSecond < 0.002 { SDL_Delay(2) }
    }
    if let store, case let journey = game.save(), !journey.isEmpty { store.write(journey) }
    platform.shutdown()
} catch {
    FileHandle.standardError.write(Data("Emberwick could not start. \(error)\n".utf8))
    exit(1)
}
