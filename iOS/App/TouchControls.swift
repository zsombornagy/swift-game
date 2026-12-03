import EmberwickCore
import UIKit

/// Playing with the thumbs: a joystick that appears under the left one, and see-through buttons for the right one.
/// Menus and dialogue have no buttons. There, the game finds out what was tapped. The counterpart to `docs/touch.js`.
final class TouchControls: UIView {
    private enum Name: CaseIterable {
        case attack, roll, interact, drink, pause, map, look

        /// These count as long as the thumb is on them, and it can slide from one to the next.
        static let held: [Name] = [.attack, .roll, .interact, .drink]
        static let small: [Name] = [.pause, .map, .look]

        /// What the game gets. The look is not its business.
        var button: Buttons {
            switch self {
            case .attack: .attack
            case .roll: .roll
            case .interact: .interact
            case .drink: .drink
            case .pause: .pause
            case .map: .map
            case .look: []
            }
        }
        var size: CGFloat {
            switch self {
            case .attack: 86
            case .roll: 66
            case .interact: 62
            case .drink: 56
            case .pause, .map, .look: 38
            }
        }
        /// '#' is a pixel.
        var icon: [String] {
            switch self {
            case .attack:
            ["..........##", ".........###", "........###.", ".......###..", "......###...", ".....###....",
             "#...###.....", "##.###......", ".####.......", "..###.......", ".##.##......", "##...##....."]
            case .roll:
            ["............", "##...##.....", ".##...##....", "..##...##...", "...##...##..", "....##...##.",
             "....##...##.", "...##...##..", "..##...##...", ".##...##....", "##...##.....", "............"]
            case .interact:
            [".##########.", "############", "############", "##..##..##..", "##..##..##..", "############",
             "############", ".##########.", "...###......", "...##.......", "...#........", "............"]
            case .drink:
            ["....####....", ".....##.....", "....#..#....", "....#..#....", "...#....#...", "..#......#..",
             ".#........#.", ".##########.", ".##########.", ".##########.", "..########..", "...######..."]
            case .pause:
            ["............", "..###..###..", "..###..###..", "..###..###..", "..###..###..", "..###..###..",
             "..###..###..", "..###..###..", "..###..###..", "..###..###..", "..###..###..", "............"]
            case .map:
            ["............", "###......###", "#..##..##..#", "#...##.#...#", "#...#..#...#", "#.#.#..#.#.#",
             "#...#..#...#", "#...#..#.#.#", "#...#..#...#", "#..##..##..#", "###......###", "............"]
            case .look:
            ["....####....", "..##..####..", ".#....#####.", ".#....#####.", "#.....######", "#.....######",
             "#.....######", "#.....######", ".#....#####.", ".#....#####.", "..##..####..", "....####...."]
            }
        }
    }

    /// What a finger does.
    private enum Finger {
        case stick(from: CGPoint)
        case small(Name)
        /// On a button, or between them.
        case on(Name?)

        var name: Name? {
            switch self {
            case .stick: nil
            case .small(let n): n
            case .on(let n): n
            }
        }
    }

    /// The screen was touched at all.
    var touched: () -> Void = {}
    /// Where there are no buttons.
    var tap: (CGPoint) -> Void = { _ in }
    var press: (Buttons) -> Void = { _ in }
    var changeLook: () -> Void = {}

    /// How far the stick goes, and how much of that does nothing.
    private static let reach: CGFloat = 44, dead: CGFloat = 0.18
    private static let pale: CGFloat = 0.62, bright: CGFloat = 0.95
    private static let dark = UIColor(red: 0x1A / 255, green: 0x14 / 255, blue: 0x23 / 255, alpha: 1)
    private static let copper = UIColor(red: 0xA3 / 255, green: 0x68 / 255, blue: 0x3F / 255, alpha: 0.63)
    private static let cream = UIColor(red: 1, green: 0xF6 / 255, blue: 0xE0 / 255, alpha: 1)

    private let stick = UIView(), knob = UIView()
    private var buttons: [Name: UIView] = [:]
    private var fingers: [UITouch: Finger] = [:]
    private var move = Vec2.zero
    private var tapped: Buttons = []
    private var playing = false
    private var gone: Set<Name> = [.interact, .drink]
    /// How large a pixel of the game is, in points.
    private var pixel: CGFloat = 1

    init() {
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        Self.round(stick, 112, Self.dark.withAlphaComponent(0.25))
        knob.frame = CGRect(x: 31, y: 31, width: 50, height: 50)
        knob.layer.cornerRadius = 25
        knob.backgroundColor = Self.cream.withAlphaComponent(0.56)
        stick.addSubview(knob)
        addSubview(stick)
        for name in Name.allCases {
            let b = UIView()
            Self.round(b, name.size, Self.dark.withAlphaComponent(0.44))
            let image = Self.draw(name.icon), width = name.size * 0.48
            let picture = UIImageView(image: image)
            picture.layer.magnificationFilter = .nearest
            picture.bounds.size = CGSize(width: width, height: width * image.size.height / image.size.width)
            picture.center = CGPoint(x: name.size / 2, y: name.size / 2)
            b.addSubview(picture)
            addSubview(b)
            buttons[name] = b
        }
        // They are only pictures. This view tells which one a finger is on.
        for v in subviews {
            v.isUserInteractionEnabled = false
            v.alpha = 0
        }
    }

    required init?(coder: NSCoder) { fatalError("There is no storyboard") }

    private static func round(_ v: UIView, _ size: CGFloat, _ color: UIColor) {
        v.bounds.size = CGSize(width: size, height: size)
        v.layer.cornerRadius = size / 2
        v.layer.borderWidth = 2
        v.layer.borderColor = cream.withAlphaComponent(0.53).cgColor
        v.backgroundColor = color
    }

    private static func draw(_ rows: [String]) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: rows[0].count, height: rows.count), format: format).image { c in
            cream.setFill()
            for (y, row) in rows.enumerated() {
                for (x, mark) in row.enumerated() where mark == "#" { c.fill(CGRect(x: x, y: y, width: 1, height: 1)) }
            }
        }
    }

    // MARK: - Where everything is

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let right = bounds.width - safeAreaInsets.right, bottom = bounds.height - safeAreaInsets.bottom
        func place(_ name: Name, fromRight x: CGFloat, fromBottom y: CGFloat) {
            buttons[name]?.center = CGPoint(x: right - x - name.size / 2, y: bottom - y - name.size / 2)
        }
        place(.attack, fromRight: 18, fromBottom: 18)
        place(.roll, fromRight: 116, fromBottom: 14)
        place(.interact, fromRight: 98, fromBottom: 92)
        place(.drink, fromRight: 22, fromBottom: 118)
        // Beside the embers.
        for (k, name) in Name.small.enumerated() {
            buttons[name]?.center = CGPoint(x: right - 52 * pixel - CGFloat(k) * 46 - name.size / 2, y: safeAreaInsets.top + 8 + name.size / 2)
        }
        if !steering { rest() }
    }

    private var steering: Bool { fingers.values.contains { if case .stick = $0 { true } else { false } } }

    private func rest() {
        move = .zero
        stick.center = CGPoint(x: safeAreaInsets.left + 26 + 56, y: bounds.height - safeAreaInsets.bottom - 22 - 56)
        knob.center = CGPoint(x: 56, y: 56)
    }

    /// Shows how everything is, and lets it fade there.
    private func mark() {
        let down = Set(fingers.values.compactMap(\.name)), steering = steering
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { [self] in
            stick.alpha = !playing ? 0 : steering ? Self.bright : Self.pale
            for (name, b) in buttons { b.alpha = !playing || gone.contains(name) ? 0 : down.contains(name) ? Self.bright : Self.pale }
        }
        for (name, b) in buttons { b.backgroundColor = down.contains(name) ? Self.copper : Self.dark.withAlphaComponent(0.44) }
    }

    // MARK: - For the game

    /// After every frame. Most of the time nothing has changed.
    func show(_ playing: Bool, canUse: Bool, hasPotion: Bool, pixel: CGFloat) {
        if pixel != self.pixel {
            self.pixel = pixel
            setNeedsLayout()
        }
        var gone: Set<Name> = []
        if !canUse { gone.insert(.interact) }
        if !hasPotion { gone.insert(.drink) }
        guard playing != self.playing || gone != self.gone else { return }
        if !playing {
            fingers = [:]
            rest()
        }
        self.playing = playing
        self.gone = gone
        mark()
    }

    /// Where the stick points, and the buttons that are held or were tapped since the last time.
    func read() -> (move: Vec2, held: Buttons) {
        var held = tapped
        tapped = []
        for case .on(let name?) in fingers.values { held.formUnion(name.button) }
        return (move, held)
    }

    // MARK: - Fingers

    /// The nearest button, also when the thumb is a little beside it.
    private func find(_ p: CGPoint, _ names: [Name]) -> Name? {
        var best: Name?, least: CGFloat = 16
        for name in names where !gone.contains(name) {
            guard let c = buttons[name]?.center else { continue }
            let off = hypot(p.x - c.x, p.y - c.y) - name.size / 2
            if off < least { (best, least) = (name, off) }
        }
        return best
    }

    /// Returns where the stick is now.
    private func push(from: CGPoint, to p: CGPoint) -> CGPoint {
        var from = from, dx = p.x - from.x, dy = p.y - from.y
        let far = hypot(dx, dy), reach = Self.reach
        if far > reach {
            // The stick comes along, so that turning back works at once.
            (dx, dy) = (dx / far * reach, dy / far * reach)
            from = CGPoint(x: p.x - dx, y: p.y - dy)
        }
        move = far < reach * Self.dead ? .zero : Vec2(Float(dx / reach), Float(dy / reach))
        stick.center = from
        knob.center = CGPoint(x: 56 + dx, y: 56 + dy)
        return from
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touched()
        for t in touches {
            let p = t.location(in: self)
            if !playing {
                tap(p)
            } else if let name = find(p, Name.small) {
                fingers[t] = .small(name)
                if name == .look { changeLook() } else { press(name.button) }
            } else if p.x < bounds.width * 0.45 {
                if !steering { fingers[t] = .stick(from: push(from: p, to: p)) }
            } else {
                let name = find(p, Name.held)
                fingers[t] = .on(name)
                if let name { tapped.formUnion(name.button) }
            }
        }
        mark()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            switch fingers[t] {
            case .stick(let from): fingers[t] = .stick(from: push(from: from, to: p))
            case .on(let old):
                let name = find(p, Name.held)
                guard name != old else { continue }
                if let name { tapped.formUnion(name.button) }
                fingers[t] = .on(name)
                mark()
            case .small, nil: break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }

    private func lift(_ touches: Set<UITouch>) {
        for t in touches { fingers[t] = nil }
        if !steering { rest() }
        mark()
    }
}
