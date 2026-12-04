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

var setup = Session.Options(seed: options.seed ?? UInt64.random(in: 1...999_999))
setup.sameSeed = options.seed != nil
setup.size = options.size
// The autopilot's journeys are not worth keeping, and must not replace the player's.
setup.demo = options.demo || options.headlessDir != nil
setup.cheats = options.cheats
let files = setup.demo ? [] : Session.files.map { SaveFile($0) }
let session = Session(setup, files: files.map { $0.read() ?? [] })

do throws(GraphicsError) {
    if let dir = options.headlessDir {
        makeFolder(dir)
        let platform = options.lowPoly ? try Platform(title: "Emberwick", hidden: true) : nil
        if platform != nil {
            _ = session.openWorld()
            session.offerLooks(lowPoly: true)
        }
        for i in 0..<options.frames {
            session.step()
            session.collectSounds(audible: false)
            guard i % options.every == 0 else { continue }
            let view = session.view, number = String(i)
            let name = dir + "/frame" + String(repeating: "0", count: max(0, 6 - number.count)) + number + ".bmp"
            func keep(_ picture: [UInt8]) throws(GraphicsError) {
                guard write(picture, to: name) else { throw GraphicsError("Cannot write \(name)") }
            }
            if let platform, let world = session.world {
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
        leave(0)
    }
    let platform = try Platform(title: "Emberwick")
    let ticksPerSecond = Double(SDL_GetPerformanceFrequency())
    let step = 1.0 / 60
    var last = SDL_GetPerformanceCounter()
    var accumulator = step
    var presented = last
    var shown = (pixels: false, triangles: false)

    session.synth.muted = options.mute
    session.abilities.quits = true
    session.abilities.fillsScreen = true
    session.abilities.hasKeyboard = true
    session.kept(!setup.demo)
    session.offerLooks(lowPoly: options.lowPoly ? true : nil)
    platform.learnKeys(session)

    func keepFiles() { while let (k, text) = session.takeFile() { session.kept(files[k].write(text)) } }

    while !platform.quit {
        platform.pumpEvents(session)
        let now = SDL_GetPerformanceCounter()
        // After a stall (window drag, sleep), drop time instead of fast-forwarding.
        accumulator = min(accumulator + Double(now - last) / ticksPerSecond, step * 5)
        last = now

        var stepped = false
        while accumulator >= step {
            accumulator -= step
            session.step()
            stepped = true
        }
        while let request = session.takeRequest() {
            switch request {
            case .fullscreen: platform.toggleFullscreen()
            case .quit: platform.quit = true
            // Triangles can always be drawn here.
            case .look: break
            }
        }
        keepFiles()
        platform.pumpAudio(session)
        let shows = session.view.interface.looks.shows
        if shows.triangles, session.openWorld() { platform.graphics.forgetScene() }
        if platform.fit(session) || stepped || shown != shows { platform.graphics.refresh(session.view) }
        shown = shows
        // Present on every refresh, blending between the last two steps.
        platform.present(session, blend: Float(accumulator / step))
        let done = SDL_GetPerformanceCounter()
        session.view.interface.meter.add(milliseconds: Float(Double(done - presented) / ticksPerSecond * 1000))
        presented = done
        // Vsync normally paces this loop, but not while the window is hidden.
        if Double(SDL_GetPerformanceCounter() - now) / ticksPerSecond < 0.002 { SDL_Delay(2) }
    }
    session.saveNow()
    keepFiles()
    platform.shutdown()
} catch {
    failToStart("Emberwick could not start. \(error.description)")
}
