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
var autopilot = Autopilot()

if let dir = options.headlessDir {
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for i in 0..<options.frames {
        game.update(autopilot.input(for: game))
        _ = game.drainSounds()
        if i % options.every == 0 {
            view.render()
            let name = String(format: "%@/frame%06d.bmp", dir, i)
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

    while !platform.quit {
        platform.pumpEvents()
        for d in platform.drainDigits() where options.cheats { Cheat(rawValue: d).map(game.cheat) }
        let now = SDL_GetPerformanceCounter()
        // After a stall (window drag, sleep), drop time instead of fast-forwarding.
        accumulator = min(accumulator + Double(now - last) / ticksPerSecond, step * 5)
        last = now

        var stepped = false
        while accumulator >= step {
            accumulator -= step
            game.update(options.demo ? autopilot.input(for: game) : platform.input())
            stepped = true
            if game.wantsNewGame {
                game = Game(seed: options.seed, size: options.size)
                game.showsCheats = options.cheats
                game.begin()
                view = PixelRenderer(game)
            }
        }
        if let store, let journey = game.saveIfDue() { store.write(journey) }
        platform.pumpAudio(game.drainSounds(), mood: game.mood)
        if try platform.fit(view) || stepped {
            view.render()
            platform.upload(view.layers)
        }
        // Present on every refresh, blending between the last two steps.
        platform.present(view, blend: Float(accumulator / step))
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
