import CSDL2
import EmberwickCore

func SDLError(_ what: String) -> GraphicsError { GraphicsError("\(what): \(String(cString: SDL_GetError()))") }

/// Everything SDL: one window, the keys and pads, one audio queue.
#if !canImport(CWindows)  // It has one thread, and no actors.
@MainActor
#endif
final class Platform {
    private let window: OpaquePointer
    private let context: SDL_GLContext
    let graphics: Graphics
    private(set) var scale = 1
    /// What the last layers were made for.
    private var fitted: (view: ObjectIdentifier, width: Int, height: Int)?
    /// The key that changes between pixel art and low poly went down.
    private var swaps = false
    private var audio: SDL_AudioDeviceID = 0
    private var pad: OpaquePointer?
    /// Rather than the keyboard, the last time.
    private(set) var usesPad = false
    private var synth = Synth()
    private(set) var quit = false
    /// Buttons that went down since the last `input()`, so that a press
    /// shorter than a frame is never lost.
    private var tapped: Buttons = []
    /// Number keys that went down since the last look.
    private var digits: [Int] = []

    /// `hidden` is for captures.
    init(title: String, muted: Bool, hidden: Bool = false) throws(GraphicsError) {
        // Holding A must walk, not offer accented letters. Homebrew's SDL2 runs on top of SDL3, which has this
        // hint (SDL_HINT_MAC_PRESS_AND_HOLD) but SDL2's headers do not. It has to be set before `SDL_Init`.
        SDL_SetHint("SDL_MAC_PRESS_AND_HOLD", "0")
        // Windows enlarges and blurs what does not say that it knows about sharp screens. Elsewhere this means nothing.
        SDL_SetHint("SDL_WINDOWS_DPI_SCALING", "1")
        guard SDL_Init(UInt32(SDL_INIT_VIDEO) | UInt32(SDL_INIT_AUDIO) | UInt32(SDL_INIT_GAMECONTROLLER)) == 0 else { throw SDLError("SDL_Init") }
        // The newest that every Mac has had for years.
        for (what, value) in [(SDL_GL_CONTEXT_MAJOR_VERSION, 3), (SDL_GL_CONTEXT_MINOR_VERSION, 3), (SDL_GL_CONTEXT_PROFILE_MASK, 1),
                              (SDL_GL_CONTEXT_FLAGS, 2), (SDL_GL_DEPTH_SIZE, 24), (SDL_GL_MULTISAMPLEBUFFERS, 1), (SDL_GL_MULTISAMPLESAMPLES, 4)] {
            SDL_GL_SetAttribute(what, Int32(value))
        }
        let centered = Int32(bitPattern: 0x2FFF_0000)  // SDL_WINDOWPOS_CENTERED, a macro Swift cannot import
        let flags = SDL_WINDOW_RESIZABLE.rawValue | SDL_WINDOW_ALLOW_HIGHDPI.rawValue | SDL_WINDOW_OPENGL.rawValue | (hidden ? SDL_WINDOW_HIDDEN.rawValue : 0)
        func open() -> OpaquePointer? { SDL_CreateWindow(title, centered, centered, Int32(Game.width * 3), Int32(Game.height * 3), flags) }
        var made = open()
        if made == nil {
            // Jagged edges are better than no game.
            SDL_GL_SetAttribute(SDL_GL_MULTISAMPLEBUFFERS, 0)
            SDL_GL_SetAttribute(SDL_GL_MULTISAMPLESAMPLES, 0)
            made = open()
        }
        guard let w = made else { throw SDLError("SDL_CreateWindow") }
        guard let c = SDL_GL_CreateContext(w) else { throw SDLError("OpenGL 3.3") }
        (window, context) = (w, c)
        SDL_GL_SetSwapInterval(1)
        graphics = try Graphics()
        // SDL2 starts out expecting text, which is what brings up the accents.
        SDL_StopTextInput()
        SDL_SetWindowMinimumSize(w, Int32(Game.width), Int32(Game.height))
        synth.muted = muted

        // A silent game beats no game: carry on if there is no audio device.
        var want = SDL_AudioSpec()
        want.freq = Int32(Synth.sampleRate)
        want.format = SDL_AudioFormat(0x8120)  // AUDIO_F32SYS on little-endian machines
        want.channels = 1
        want.samples = 512
        audio = SDL_OpenAudioDevice(nil, 0, &want, nil, 0)
        if audio != 0 { SDL_PauseAudioDevice(audio, 0) }
    }

    func shutdown() {
        if let pad { SDL_GameControllerClose(pad) }
        if audio != 0 { SDL_CloseAudioDevice(audio) }
        SDL_GL_DeleteContext(context)
        SDL_DestroyWindow(window)
        SDL_Quit()
    }

    // MARK: - Input

    private static let keys: [(SDL_Scancode, Buttons)] = [
        (SDL_SCANCODE_J, .attack), (SDL_SCANCODE_SPACE, .attack), (SDL_SCANCODE_X, .attack),
        (SDL_SCANCODE_K, .roll), (SDL_SCANCODE_LSHIFT, .roll), (SDL_SCANCODE_C, .roll),
        (SDL_SCANCODE_E, .interact), (SDL_SCANCODE_M, .map), (SDL_SCANCODE_TAB, .map),
        (SDL_SCANCODE_Q, .drink), (SDL_SCANCODE_ESCAPE, .pause), (SDL_SCANCODE_RETURN, .confirm),
    ]
    private static let padButtons: [(SDL_GameControllerButton, Buttons)] = [
        (SDL_CONTROLLER_BUTTON_X, .attack), (SDL_CONTROLLER_BUTTON_B, .roll), (SDL_CONTROLLER_BUTTON_A, .interact),
        (SDL_CONTROLLER_BUTTON_Y, .drink), (SDL_CONTROLLER_BUTTON_BACK, .map), (SDL_CONTROLLER_BUTTON_START, .pause),
    ]

    func pumpEvents() {
        var e = SDL_Event()
        while SDL_PollEvent(&e) != 0 {
            switch SDL_EventType(rawValue: SDL_EventType.RawValue(e.type)) {
            case SDL_QUIT: quit = true
            case SDL_KEYDOWN where e.key.repeat == 0:
                let code = e.key.keysym.scancode
                usesPad = false
                for (k, b) in Self.keys where k == code { tapped.insert(b) }
                let key = Int(code.rawValue) - Int(SDL_SCANCODE_1.rawValue)
                // 1 to 9 are in a row, and 0 comes after them.
                if (0..<10).contains(key) { digits.append((key + 1) % 10) }
                if code == SDL_SCANCODE_F { toggleFullscreen() }
                if code == SDL_SCANCODE_V { swaps.toggle() }
                if code == SDL_SCANCODE_N { synth.muted.toggle() }
            case SDL_CONTROLLERBUTTONDOWN:
                usesPad = true
                for (k, b) in Self.padButtons where k.rawValue == Int32(e.cbutton.button) { tapped.insert(b) }
                if Int32(e.cbutton.button) == SDL_CONTROLLER_BUTTON_RIGHTSHOULDER.rawValue { swaps.toggle() }
            case SDL_CONTROLLERDEVICEADDED where pad == nil:
                pad = SDL_GameControllerOpen(e.cdevice.which)
            case SDL_CONTROLLERDEVICEREMOVED:
                if let p = pad, SDL_GameControllerGetAttached(p) == SDL_FALSE { SDL_GameControllerClose(p); pad = nil }
            default: break
            }
        }
    }

    private func toggleFullscreen() {
        let full = SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN.rawValue != 0
        SDL_SetWindowFullscreen(window, full ? 0 : SDL_WINDOW_FULLSCREEN_DESKTOP.rawValue)
    }

    func drainSwap() -> Bool { defer { swaps = false }; return swaps }
    func drainDigits() -> [Int] { defer { digits.removeAll() }; return digits }

    func input() -> Input {
        var out = Input()
        if let state = SDL_GetKeyboardState(nil) {
            func down(_ c: SDL_Scancode) -> Float { state[Int(c.rawValue)] != 0 ? 1 : 0 }
            out.move.x = max(down(SDL_SCANCODE_D), down(SDL_SCANCODE_RIGHT)) - max(down(SDL_SCANCODE_A), down(SDL_SCANCODE_LEFT))
            out.move.y = max(down(SDL_SCANCODE_S), down(SDL_SCANCODE_DOWN)) - max(down(SDL_SCANCODE_W), down(SDL_SCANCODE_UP))
            for (k, b) in Self.keys where down(k) > 0 { out.held.insert(b) }
        }
        if let pad {
            let x = Float(SDL_GameControllerGetAxis(pad, SDL_CONTROLLER_AXIS_LEFTX)) / 32767
            let y = Float(SDL_GameControllerGetAxis(pad, SDL_CONTROLLER_AXIS_LEFTY)) / 32767
            if Vec2(x, y).length > 0.25 { out.move = Vec2(x, y); usesPad = true }
            func down(_ b: SDL_GameControllerButton) -> Float { Float(SDL_GameControllerGetButton(pad, b)) }
            let cross = Vec2(down(SDL_CONTROLLER_BUTTON_DPAD_RIGHT) - down(SDL_CONTROLLER_BUTTON_DPAD_LEFT),
                             down(SDL_CONTROLLER_BUTTON_DPAD_DOWN) - down(SDL_CONTROLLER_BUTTON_DPAD_UP))
            if cross.length > 0 { out.move = cross }
            for (k, b) in Self.padButtons where SDL_GameControllerGetButton(pad, k) != 0 { out.held.insert(b) }
        }
        out.held.formUnion(tapped)
        tapped = []
        return out
    }

    // MARK: - Output

    /// The window in screen pixels.
    private var size: (w: Int32, h: Int32) {
        var w: Int32 = 0, h: Int32 = 0
        SDL_GL_GetDrawableSize(window, &w, &h)
        return (w, h)
    }

    /// Fits the game to the window. Returns whether it has to be drawn again.
    func fit(_ view: PixelRenderer) -> Bool {
        let size = size
        scale = view.fit(width: Int(size.w), height: Int(size.h))
        let now = (view: ObjectIdentifier(view), width: view.layers.width, height: view.layers.height)
        if let fitted, fitted == now { return false }
        fitted = now
        return true
    }

    func present(_ view: PixelRenderer, _ world: LowPolyRenderer?, blend: Float) {
        let (w, h) = size
        if view.interface.looks.shows.triangles { world?.frame(blend: blend, width: Int(w), height: Int(h), zoom: scale, dim: view.interface.worldDim) }
        graphics.draw(view, world, blend: blend, scale: scale, width: w, height: h)
        SDL_GL_SwapWindow(window)
    }

    /// Tops the queue up to roughly 60 ms. Queueing from the main loop avoids
    /// a realtime callback, and with it any cross-thread state.
    func pumpAudio(_ sounds: [Sound], mood: Mood) {
        guard audio != 0 else { return }
        synth.setMood(mood)
        for s in sounds { synth.trigger(s) }
        let queued = Int(SDL_GetQueuedAudioSize(audio)) / 4
        let need = Synth.sampleRate * 6 / 100 - queued
        guard need > 0 else { return }
        synth.render(need).withUnsafeBytes { _ = SDL_QueueAudio(audio, $0.baseAddress, UInt32($0.count)) }
    }
}
