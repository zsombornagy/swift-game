import CSDL2
import EmberwickCore
import Foundation

let options = Options(Array(CommandLine.arguments.dropFirst()))
let game = Game(seed: options.seed)
var autopilot = Autopilot()

if let dir = options.headlessDir {
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for i in 0..<options.frames {
        game.update(autopilot.input(for: game))
        _ = game.drainSounds()
        if i % options.every == 0 {
            game.render()
            let name = String(format: "%@/frame%06d.bmp", dir, i)
            try encodeBMP(game.frame, width: Game.width, height: Game.height).write(to: URL(fileURLWithPath: name))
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

    while !platform.quit {
        platform.pumpEvents()
        let now = SDL_GetPerformanceCounter()
        // After a stall (window drag, sleep), drop time instead of fast-forwarding.
        accumulator = min(accumulator + Double(now - last) / ticksPerSecond, step * 5)
        last = now

        var stepped = false
        while accumulator >= step {
            accumulator -= step
            game.update(options.demo ? autopilot.input(for: game) : platform.input())
            stepped = true
        }
        platform.pumpAudio(game.drainSounds(), mood: game.mood)
        if stepped {
            game.render()
            platform.present(game.frame)
        } else {
            SDL_Delay(1)
        }
    }
    platform.shutdown()
} catch {
    FileHandle.standardError.write(Data("Emberwick could not start. \(error)\n".utf8))
    exit(1)
}
