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
    /// What the last layers were made for.
    private var fitted: (view: ObjectIdentifier, width: Int, height: Int)?
    private var audio: SDL_AudioDeviceID = 0
    /// Every gamepad there is, with the buttons that are down as `PadButton` counts them.
    private var pads: [(id: SDL_JoystickID, pad: OpaquePointer, buttons: UInt32)] = []
    var quit = false

    /// `hidden` is for captures.
    init(title: String, hidden: Bool = false) throws(GraphicsError) {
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
        for p in pads { SDL_GameControllerClose(p.pad) }
        if audio != 0 { SDL_CloseAudioDevice(audio) }
        SDL_GL_DeleteContext(context)
        SDL_DestroyWindow(window)
        SDL_Quit()
    }

    // MARK: - Input

    func pumpEvents(_ session: Session) {
        var e = SDL_Event(), moved: Set<SDL_JoystickID> = []
        while SDL_PollEvent(&e) != 0 {
            switch SDL_EventType(rawValue: SDL_EventType.RawValue(e.type)) {
            case SDL_QUIT: quit = true
            case SDL_KEYDOWN where e.key.repeat == 0:
                guard let k = UInt8(exactly: e.key.keysym.scancode.rawValue) else { continue }
                learn(k, e.key.keysym.sym, session)
                session.press(key: k)
            case SDL_KEYUP:
                if let k = UInt8(exactly: e.key.keysym.scancode.rawValue) { session.release(key: k) }
            case SDL_WINDOWEVENT where e.window.event == UInt8(SDL_WINDOWEVENT_FOCUS_LOST.rawValue): session.releaseKeys()
            case SDL_MOUSEMOTION where e.motion.which != UInt32.max:
                let p = spot(e.motion.x, e.motion.y, session)
                session.point(x: p.x, y: p.y)
            case SDL_MOUSEBUTTONDOWN where e.button.button == 1 && session.takesClicks:
                let p = spot(e.button.x, e.button.y, session)
                session.tap(x: p.x, y: p.y)
            case SDL_CONTROLLERBUTTONDOWN:
                // Told at once, or a press shorter than a frame would be lost.
                guard let k = pads.firstIndex(where: { $0.id == e.cbutton.which }), e.cbutton.button < 32 else { continue }
                pads[k].buttons |= 1 << UInt32(e.cbutton.button)
                tell(k, session)
            case SDL_CONTROLLERBUTTONUP:
                guard let k = pads.firstIndex(where: { $0.id == e.cbutton.which }), e.cbutton.button < 32 else { continue }
                pads[k].buttons &= ~(1 << UInt32(e.cbutton.button))
                tell(k, session)
            case SDL_CONTROLLERAXISMOTION: moved.insert(e.caxis.which)
            case SDL_CONTROLLERDEVICEADDED:
                guard let pad = SDL_GameControllerOpen(e.cdevice.which) else { continue }
                let id = SDL_JoystickInstanceID(SDL_GameControllerGetJoystick(pad))
                if !pads.contains(where: { $0.id == id }) { pads.append((id, pad, 0)) }
            case SDL_CONTROLLERDEVICEREMOVED:
                guard let k = pads.firstIndex(where: { $0.id == e.cdevice.which }) else { continue }
                session.remove(pad: Int(pads[k].id))
                SDL_GameControllerClose(pads[k].pad)
                pads.remove(at: k)
            default: break
            }
        }
        for k in pads.indices where moved.contains(pads[k].id) { tell(k, session) }
    }

    private func tell(_ k: Int, _ session: Session) {
        let pad = pads[k].pad
        func axis(_ a: SDL_GameControllerAxis) -> Float { Float(SDL_GameControllerGetAxis(pad, a)) / 32767 }
        var buttons = pads[k].buttons
        for (trigger, button) in [(SDL_CONTROLLER_AXIS_TRIGGERLEFT, PadButton.leftTrigger), (SDL_CONTROLLER_AXIS_TRIGGERRIGHT, .rightTrigger)] {
            // SDL has other buttons with these numbers, such as paddles.
            buttons &= ~(1 << UInt32(button.rawValue))
            if axis(trigger) > 0.5 { buttons |= 1 << UInt32(button.rawValue) }
        }
        session.update(pad: Int(pads[k].id), buttons: buttons, stick: Vec2(axis(SDL_CONTROLLER_AXIS_LEFTX), axis(SDL_CONTROLLER_AXIS_LEFTY)))
    }

    /// Where the mouse is, in pixels of the game. `Graphics` puts its view in the middle.
    private func spot(_ x: Int32, _ y: Int32, _ session: Session) -> (x: Int, y: Int) {
        var w: Int32 = 1, h: Int32 = 1
        SDL_GetWindowSize(window, &w, &h)
        let size = size, l = session.view.layers
        func place(_ at: Int32, _ window: Int32, _ pixels: Int32, _ view: Int) -> Int {
            let p = Int(at) * Int(pixels) / max(1, Int(window)) - (Int(pixels) - view * session.scale) / 2
            return p < 0 ? -1 : p / session.scale
        }
        return (place(x, w, size.w, l.width), place(y, h, size.h, l.height))
    }

    /// What is printed on the keys here.
    func learnKeys(_ session: Session) {
        for k in UInt8(4)...100 { learn(k, SDL_GetKeyFromScancode(SDL_Scancode(rawValue: SDL_Scancode.RawValue(k))), session) }
    }
    private func learn(_ k: UInt8, _ code: SDL_Keycode, _ session: Session) { if code > 0 { session.label(key: k, UInt32(code)) } }

    func toggleFullscreen() {
        let full = SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN.rawValue != 0
        SDL_SetWindowFullscreen(window, full ? 0 : SDL_WINDOW_FULLSCREEN_DESKTOP.rawValue)
    }

    // MARK: - Output

    /// The window in screen pixels.
    private var size: (w: Int32, h: Int32) {
        var w: Int32 = 0, h: Int32 = 0
        SDL_GL_GetDrawableSize(window, &w, &h)
        return (w, h)
    }

    /// Fits the game to the window. Returns whether it has to be drawn again.
    func fit(_ session: Session) -> Bool {
        let size = size
        session.fit(width: Int(size.w), height: Int(size.h))
        let view = session.view
        let now = (view: ObjectIdentifier(view), width: view.layers.width, height: view.layers.height)
        if let fitted, fitted == now { return false }
        fitted = now
        return true
    }

    func present(_ session: Session, blend: Float) {
        let (w, h) = size, view = session.view, world = session.world, scale = session.scale
        if view.interface.looks.shows.triangles { world?.frame(blend: blend, width: Int(w), height: Int(h), zoom: scale, dim: view.interface.worldDim, slow: view.interface.meter.slow) }
        graphics.draw(view, world, blend: blend, scale: scale, width: w, height: h)
        SDL_GL_SwapWindow(window)
    }

    /// Tops the queue up to roughly 60 ms. Queueing from the main loop avoids
    /// a realtime callback, and with it any cross-thread state.
    func pumpAudio(_ session: Session) {
        session.collectSounds(audible: audio != 0)
        guard audio != 0 else { return }
        let queued = Int(SDL_GetQueuedAudioSize(audio)) / 4
        let need = Synth.sampleRate * 6 / 100 - queued
        guard need > 0 else { return }
        session.synth.render(need).withUnsafeBytes { _ = SDL_QueueAudio(audio, $0.baseAddress, UInt32($0.count)) }
    }
}
