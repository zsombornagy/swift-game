import CSDL2
import EmberwickCore

struct SDLError: Error, CustomStringConvertible {
    let description: String
    init(_ what: String) { description = "\(what): \(String(cString: SDL_GetError()))" }
}

/// Everything SDL: one window, a texture per layer, one audio queue.
@MainActor
final class Platform {
    private let window: OpaquePointer
    private let renderer: OpaquePointer
    /// Back, player, front, interface.
    /// One for each layer, made anew when the view changes size.
    private var textures: [OpaquePointer] = []
    private var view = (width: 0, height: 0)
    private var scale = 1
    private var audio: SDL_AudioDeviceID = 0
    private var pad: OpaquePointer?
    private var synth = Synth()
    private(set) var quit = false
    /// Buttons that went down since the last `input()`, so that a press
    /// shorter than a frame is never lost.
    private var tapped: Buttons = []
    /// Number keys that went down since the last look.
    private var digits: [Int] = []

    init(title: String, muted: Bool) throws {
        // Holding A must walk, not offer accented letters. Homebrew's SDL2 runs on top of SDL3, which has this
        // hint (SDL_HINT_MAC_PRESS_AND_HOLD) but SDL2's headers do not. It has to be set before `SDL_Init`.
        SDL_SetHint("SDL_MAC_PRESS_AND_HOLD", "0")
        guard SDL_Init(UInt32(SDL_INIT_VIDEO) | UInt32(SDL_INIT_AUDIO) | UInt32(SDL_INIT_GAMECONTROLLER)) == 0 else { throw SDLError("SDL_Init") }
        SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, "nearest")
        let centered = Int32(bitPattern: 0x2FFF_0000)  // SDL_WINDOWPOS_CENTERED, a macro Swift cannot import
        let flags = SDL_WINDOW_RESIZABLE.rawValue | SDL_WINDOW_ALLOW_HIGHDPI.rawValue
        guard let w = SDL_CreateWindow(title, centered, centered, Int32(Game.width * 3), Int32(Game.height * 3), flags) else {
            throw SDLError("SDL_CreateWindow")
        }
        guard let r = SDL_CreateRenderer(w, -1, SDL_RENDERER_PRESENTVSYNC.rawValue) ?? SDL_CreateRenderer(w, -1, 0) else {
            throw SDLError("SDL_CreateRenderer")
        }
        (window, renderer) = (w, r)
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
        for t in textures { SDL_DestroyTexture(t) }
        SDL_DestroyRenderer(renderer)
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
                for (k, b) in Self.keys where k == code { tapped.insert(b) }
                let key = Int(code.rawValue) - Int(SDL_SCANCODE_1.rawValue)
                // 1 to 9 are in a row, and 0 comes after them.
                if (0..<10).contains(key) { digits.append((key + 1) % 10) }
                if code == SDL_SCANCODE_F { toggleFullscreen() }
                if code == SDL_SCANCODE_N { synth.muted.toggle() }
            case SDL_CONTROLLERBUTTONDOWN:
                for (k, b) in Self.padButtons where k.rawValue == Int32(e.cbutton.button) { tapped.insert(b) }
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
            if Vec2(x, y).length > 0.25 { out.move = Vec2(x, y) }
            for (k, b) in Self.padButtons where SDL_GameControllerGetButton(pad, k) != 0 { out.held.insert(b) }
        }
        out.held.formUnion(tapped)
        tapped = []
        return out
    }

    // MARK: - Output

    /// Fits the game to the window. Returns whether it has to be drawn again.
    func fit(_ game: PixelRenderer) throws -> Bool {
        var w: Int32 = 0, h: Int32 = 0
        SDL_GetRendererOutputSize(renderer, &w, &h)
        scale = game.fit(width: Int(w), height: Int(h))
        let l = game.layers
        guard view != (l.width, l.height) else { return false }
        view = (l.width, l.height)
        for t in textures { SDL_DestroyTexture(t) }
        textures = []
        for i in 0..<4 {
            let (tw, th) = i < 3 ? (l.layerWidth, l.layerHeight) : view
            guard let t = SDL_CreateTexture(renderer, UInt32(SDL_PIXELFORMAT_ARGB8888.rawValue), Int32(SDL_TEXTUREACCESS_STREAMING.rawValue),
                                            Int32(tw), Int32(th)) else { throw SDLError("SDL_CreateTexture") }
            SDL_SetTextureBlendMode(t, i == 0 ? SDL_BLENDMODE_NONE : SDL_BLENDMODE_BLEND)
            textures.append(t)
        }
        return true
    }

    func upload(_ layers: Layers) {
        for (i, pixels) in [layers.back, layers.player, layers.front, layers.ui].enumerated() {
            let pitch = Int32((i < 3 ? layers.layerWidth : layers.width) * 4)
            pixels.withUnsafeBytes { _ = SDL_UpdateTexture(textures[i], nil, $0.baseAddress, pitch) }
        }
    }

    /// Layers land on screen pixels, not game pixels, so scrolling is several
    /// times finer than the art itself.
    func present(_ game: PixelRenderer, blend: Float) {
        let offsets = game.placement(blend: blend, scale: scale)
        var w: Int32 = 0, h: Int32 = 0
        SDL_GetRendererOutputSize(renderer, &w, &h)
        let s = Int32(scale), vw = Int32(view.width) * s, vh = Int32(view.height) * s
        var frame = SDL_Rect(x: (w - vw) / 2, y: (h - vh) / 2, w: vw, h: vh)
        SDL_RenderSetClipRect(renderer, nil)
        SDL_SetRenderDrawColor(renderer, 0x1A, 0x14, 0x23, 255)
        SDL_RenderClear(renderer)
        SDL_RenderSetClipRect(renderer, &frame)
        for (i, offset) in [offsets.world, offsets.player, offsets.world, .zero].enumerated() {
            let overhang = i < 3 ? Int32(PixelRenderer.margin) * 2 * s : 0
            var dst = SDL_Rect(x: frame.x + Int32(offset.x), y: frame.y + Int32(offset.y),
                               w: vw + overhang, h: vh + overhang)
            SDL_RenderCopy(renderer, textures[i], nil, &dst)
        }
        SDL_RenderPresent(renderer)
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
