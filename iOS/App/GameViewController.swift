import EmberwickCore
import GLKit
import OpenGLES
import UIKit

/// The iPhone's counterpart to `main.swift` and `Platform.swift`: runs the game, and shows it with the same `Graphics`.
final class GameViewController: UIViewController, GLKViewDelegate {
    private let store = SaveFile("save.txt")
    /// The look that was chosen last. It belongs to the player and not to the journey, so a new game keeps it.
    private let lookStore = SaveFile("look.txt")
    private var game: Game
    private var view2D: PixelRenderer
    /// Made when it is first wanted.
    private var world: LowPolyRenderer?

    private let context = EAGLContext(api: .openGLES3)
    private var graphics: Graphics?
    private var screen: GLKView { view as! GLKView }
    private let touch = TouchControls()
    private let pad = Pad()
    private let speaker = Speaker()
    private var link: CADisplayLink?

    private let step = 1.0 / 60
    private var accumulator = 1.0 / 60
    /// When the last frame was, or 0 after a break.
    private var last = 0.0
    private var scale = 1
    private var fitted = (width: 0, height: 0)
    private var shown = (pixels: false, triangles: false)
    private var controls = Game.Controls.touch
    /// Buttons that went down since the last step, so that a short tap is never lost.
    private var tapped: Buttons = []
    private var swaps = false

    init() {
        game = store.read().flatMap { Game(saved: $0) } ?? Self.newGame()
        view2D = PixelRenderer(game)
        super.init(nibName: nil, bundle: nil)
        // The simulator has no graphics card, and takes seconds for every frame in 3D. There, it is pixel art only.
        #if !targetEnvironment(simulator)
        view2D.interface.looks.offer(lowPoly: lookStore.read() == Array("3d".utf8), game.phase)
        #endif
        game.showsQuitKey = false
    }

    required init?(coder: NSCoder) { fatalError("There is no storyboard") }

    private static func newGame() -> Game { Game(seed: UInt64.random(in: 1...999_999)) }

    // MARK: - The screen

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    /// A thumb at the edge must not leave the game. The first swipe only wakes the bar, and the second one counts.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func loadView() {
        let v = GLKView(frame: .zero)
        v.drawableDepthFormat = .format24
        #if !targetEnvironment(simulator)
        v.drawableMultisample = .multisample4X
        #endif
        v.enableSetNeedsDisplay = false
        v.delegate = self
        view = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0x1A / 255, green: 0x14 / 255, blue: 0x23 / 255, alpha: 1)
        do {
            guard let context else { throw GraphicsError("There is no OpenGL ES 3") }
            screen.context = context
            EAGLContext.setCurrent(context)
            graphics = try Graphics()
        } catch {
            complain("Emberwick could not start. \(error)")
            return
        }

        touch.frame = view.bounds
        touch.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        touch.touched = { [unowned self] in controls = .touch }
        touch.press = { [unowned self] in tapped.formUnion($0) }
        touch.changeLook = { [unowned self] in swaps.toggle() }
        touch.tap = { [unowned self] in tap($0) }
        view.addSubview(touch)

        let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The pixels of the panel itself. Some phones shrink what is drawn for `scale`, which would smear the art.
        guard let panel = view.window?.windowScene?.screen, view.bounds.height > 0 else { return }
        #if targetEnvironment(simulator)
        // It has no graphics card, and would take very long for every pixel of a phone. This is twice the size of the game.
        let dense = min(panel.nativeScale, CGFloat(Game.height * 2 + 1) / view.bounds.height)
        #else
        let dense = panel.nativeScale
        #endif
        if abs(view.contentScaleFactor - dense) > 0.001 { view.contentScaleFactor = dense }
    }

    private func complain(_ text: String) {
        let label = UILabel(frame: view.bounds.insetBy(dx: 60, dy: 20))
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = .white
        label.text = text
        view.addSubview(label)
    }

    // MARK: - Coming and going

    func resume() {
        guard graphics != nil else { return }
        last = 0
        speaker.start()
        link?.isPaused = false
    }

    /// This may be the last that is heard of the player. Besides, drawing in the background would end the app.
    func suspend() {
        link?.isPaused = true
        speaker.stop()
        if case let journey = game.save(), !journey.isEmpty { store.write(journey) }
        if let context, graphics != nil {
            EAGLContext.setCurrent(context)
            glFinish()
        }
    }

    /// Nobody wants to come back into the middle of a fight.
    func openPauseMenu() {
        if view2D.interface.acts { tapped.insert(.pause) }
    }

    // MARK: - Input

    /// Where the game's view begins on the screen, in pixels of the panel. `Graphics` puts it in the middle.
    private var corner: (x: Int, y: Int) { ((fitted.width - view2D.layers.width * scale) / 2, (fitted.height - view2D.layers.height * scale) / 2) }

    private func tap(_ point: CGPoint) {
        let dense = view.contentScaleFactor
        let x = (point.x * dense - CGFloat(corner.x)) / CGFloat(scale), y = (point.y * dense - CGFloat(corner.y)) / CGFloat(scale)
        switch view2D.interface.tap(Int(x.rounded(.down)), Int(y.rounded(.down))) {
        case .press(let b): tapped.formUnion(b)
        case .changeLook: swaps.toggle()
        }
    }

    private func input() -> Input {
        let p = pad.read()
        if p.used { controls = .pad }
        if p.changesLook { swaps.toggle() }
        let thumbs = touch.read()
        defer { tapped = [] }
        return Input(move: thumbs.move == .zero ? p.move : thumbs.move, held: p.held.union(thumbs.held).union(tapped))
    }

    // MARK: - The loop

    @objc private func frame(_ link: CADisplayLink) {
        guard let graphics, let context else { return }
        let now = link.timestamp
        if last > 0 {
            // After a stall, drop time instead of fast-forwarding.
            accumulator = min(accumulator + now - last, step * 5)
            view2D.interface.meter.add(milliseconds: Float((now - last) * 1000))
        }
        last = now

        EAGLContext.setCurrent(context)
        if swaps {
            swaps = false
            view2D.interface.looks.change()
            lookStore.write(Array((view2D.interface.looks.lowPoly ? "3d" : "pixels").utf8))
        }
        var stepped = false
        while accumulator >= step {
            accumulator -= step
            let input = input()
            game.controls = controls
            game.update(input)
            // It keeps up even while it is not shown, so that it is in the right place when it is.
            world?.step()
            view2D.interface.looks.step(game.phase)
            stepped = true
            if game.wantsNewGame { startNewGame(graphics) }
        }
        if let journey = game.saveIfDue() { view2D.interface.savesItself = store.write(journey) }
        speaker.pump(game.drainSounds(), mood: game.mood)

        screen.bindDrawable()
        let resized = fit(width: screen.drawableWidth, height: screen.drawableHeight)
        guard fitted.width > 0, fitted.height > 0 else { return }
        let shows = view2D.interface.looks.shows
        if shows.triangles && world == nil { world = LowPolyRenderer(game) }
        if resized || stepped || shown != shows { graphics.refresh(view2D) }
        shown = shows
        let i = view2D.interface
        touch.show(controls == .touch && i.acts, canUse: i.canUse, hasPotion: i.hasPotion, pixel: CGFloat(scale) / view.contentScaleFactor)
        // A gamepad does not keep the screen awake by itself.
        if UIApplication.shared.isIdleTimerDisabled != (controls == .pad) { UIApplication.shared.isIdleTimerDisabled = controls == .pad }
        screen.display()
    }

    private func startNewGame(_ graphics: Graphics) {
        game = Self.newGame()
        game.showsQuitKey = false
        game.controls = controls
        game.begin()
        let old = view2D.interface
        view2D = PixelRenderer(game)
        view2D.interface.carryOn(from: old)
        world = old.looks.shows.triangles ? LowPolyRenderer(game) : nil
        graphics.forgetScene()
        fitted = (0, 0)
    }

    private var keptClear = UIEdgeInsets.zero

    /// Fits the game to the screen. Returns whether it has to be drawn again.
    private func fit(width: Int, height: Int) -> Bool {
        let safe = view.safeAreaInsets
        guard fitted != (width, height) || keptClear != safe else { return false }
        fitted = (width, height)
        keptClear = safe
        guard width > 0, height > 0 else { return false }
        scale = view2D.fit(width: width, height: height)
        // Keeps hearts and embers out of the round corners, and from under the camera.
        func hidden(_ inset: CGFloat, _ outside: Int) -> Int {
            Int((max(0, inset * view.contentScaleFactor - CGFloat(outside)) / CGFloat(scale)).rounded(.up))
        }
        view2D.interface.hidden = (hidden(safe.left, corner.x), hidden(safe.right, corner.x), hidden(safe.top, corner.y))
        return true
    }

    func glkView(_ view: GLKView, drawIn rect: CGRect) {
        guard let graphics else { return }
        // Unlike elsewhere, the screen is not framebuffer 0.
        var target: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &target)
        let blend = Float(accumulator / step)
        if shown.triangles { world?.frame(blend: blend, width: fitted.width, height: fitted.height, zoom: scale, dim: view2D.interface.worldDim) }
        graphics.draw(view2D, world, blend: blend, scale: scale, width: Int32(fitted.width), height: Int32(fitted.height), target: UInt32(target))
    }
}
