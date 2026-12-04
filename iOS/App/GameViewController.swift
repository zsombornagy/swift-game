import EmberwickCore
import GLKit
import OpenGLES
import UIKit

/// The iPhone's counterpart to `main.swift` and `Platform.swift`: runs the game, and shows it with the same `Graphics`.
final class GameViewController: UIViewController, GLKViewDelegate {
    private let files = Session.files.map { SaveFile($0) }
    private let session: Session

    private let context = EAGLContext(api: .openGLES3)
    private var graphics: Graphics?
    private var screen: GLKView { view as! GLKView }
    private let touch = TouchControls()
    private let pads = Pads()
    private let speaker = Speaker()
    private var link: CADisplayLink?

    private let step = 1.0 / 60
    private var accumulator = 1.0 / 60
    /// When the last frame was, or 0 after a break.
    private var last = 0.0
    private var fitted = (width: 0, height: 0)
    private var shown = (pixels: false, triangles: false)

    init() {
        session = Session(Session.Options(seed: UInt64.random(in: 1...999_999)), files: files.map { $0.read() ?? [] }, uses: .touch)
        super.init(nibName: nil, bundle: nil)
        // The simulator has no graphics card, and takes seconds for every frame in 3D. There, it is pixel art only.
        #if !targetEnvironment(simulator)
        session.offerLooks()
        #endif
    }

    required init?(coder: NSCoder) { fatalError("There is no storyboard") }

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
        touch.touched = { [unowned self] in session.touched() }
        touch.press = { [unowned self] in session.tap($0) }
        touch.changeLook = { [unowned self] in session.tapLook() }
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
        session.saveNow()
        keepFiles()
        if let context, graphics != nil {
            EAGLContext.setCurrent(context)
            glFinish()
        }
    }

    /// Nobody wants to come back into the middle of a fight.
    func openPauseMenu() { session.pause() }

    private func keepFiles() { while let (k, text) = session.takeFile() { session.kept(files[k].write(text)) } }

    // MARK: - Input

    /// Where the game's view begins on the screen, in pixels of the panel. `Graphics` puts it in the middle.
    private var corner: (x: Int, y: Int) {
        let l = session.view.layers
        return ((fitted.width - l.width * session.scale) / 2, (fitted.height - l.height * session.scale) / 2)
    }

    private func tap(_ point: CGPoint) {
        let dense = view.contentScaleFactor, scale = CGFloat(session.scale)
        let x = (point.x * dense - CGFloat(corner.x)) / scale, y = (point.y * dense - CGFloat(corner.y)) / scale
        session.tap(x: Int(x.rounded(.down)), y: Int(y.rounded(.down)))
    }

    // MARK: - The loop

    @objc private func frame(_ link: CADisplayLink) {
        guard let graphics, let context else { return }
        let now = link.timestamp
        if last > 0 {
            // After a stall, drop time instead of fast-forwarding.
            accumulator = min(accumulator + now - last, step * 5)
            session.view.interface.meter.add(milliseconds: Float((now - last) * 1000))
        }
        last = now

        EAGLContext.setCurrent(context)
        var stepped = false
        while accumulator >= step {
            accumulator -= step
            pads.read(into: session)
            session.update(thumbs: touch.read())
            session.step()
            stepped = true
        }
        // The app fills the screen already, the system ends it, and triangles can always be drawn, so nothing is left to do.
        while session.takeRequest() != nil {}
        keepFiles()
        speaker.pump(session)

        screen.bindDrawable()
        let resized = fit(width: screen.drawableWidth, height: screen.drawableHeight)
        guard fitted.width > 0, fitted.height > 0 else { return }
        let i = session.view.interface, shows = i.looks.shows
        if shows.triangles, session.openWorld() { graphics.forgetScene() }
        if resized || stepped || shown != shows { graphics.refresh(session.view) }
        shown = shows
        touch.show(session.uses == .touch && i.acts, canUse: i.canUse, hasPotion: i.hasPotion, pixel: CGFloat(session.scale) / view.contentScaleFactor)
        // A gamepad does not keep the screen awake by itself.
        if UIApplication.shared.isIdleTimerDisabled != (session.uses == .pad) { UIApplication.shared.isIdleTimerDisabled = session.uses == .pad }
        screen.display()
    }

    private var keptClear = UIEdgeInsets.zero

    /// Fits the game to the screen. Returns whether it has to be drawn again.
    private func fit(width: Int, height: Int) -> Bool {
        let safe = view.safeAreaInsets
        guard fitted != (width, height) || keptClear != safe else { return false }
        fitted = (width, height)
        keptClear = safe
        guard width > 0, height > 0 else { return false }
        session.fit(width: width, height: height)
        // Keeps hearts and embers out of the round corners, and from under the camera.
        func hidden(_ inset: CGFloat, _ outside: Int) -> Int {
            Int((max(0, inset * view.contentScaleFactor - CGFloat(outside)) / CGFloat(session.scale)).rounded(.up))
        }
        session.view.interface.hidden = (hidden(safe.left, corner.x), hidden(safe.right, corner.x), hidden(safe.top, corner.y))
        return true
    }

    func glkView(_ view: GLKView, drawIn rect: CGRect) {
        guard let graphics else { return }
        // Unlike elsewhere, the screen is not framebuffer 0.
        var target: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &target)
        let blend = Float(accumulator / step)
        if shown.triangles { session.world?.frame(blend: blend, width: fitted.width, height: fitted.height, zoom: session.scale, dim: session.view.interface.worldDim, slow: session.view.interface.meter.slow) }
        graphics.draw(session.view, session.world, blend: blend, scale: session.scale, width: Int32(fitted.width), height: Int32(fitted.height), target: UInt32(target))
    }
}
